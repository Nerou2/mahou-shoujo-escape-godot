using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Text;
using System.Threading;

namespace Room21
{
    // No outbound sockets. Both the authenticated phone and joining players
    // connect to the same loopback listener through the user's TCP mapping.
    sealed class RoomRelay : IDisposable
    {
        readonly object gate = new object();
        readonly TcpListener listener;
        readonly HashSet<TcpClient> sockets = new HashSet<TcpClient>();
        readonly List<Guest> waiting = new List<Guest>();
        volatile bool stopping;
        int standby, active;
        internal const int MaxPlayers = 15; // The host occupies seat 1.
        const int MaxStandby = 2;
        const int MaxSockets = 2 * MaxPlayers + MaxStandby + 4; // Include handshakes in flight.
        public readonly string Code = RandomHex(6).ToUpperInvariant();

        sealed class Guest
        {
            public Wire Wire;
            public Pair Match;
        }
        sealed class Pair
        {
            public Wire Host, Guest;
            public bool Ready, Ended;
        }

        public RoomRelay(int port)
        {
            listener = new TcpListener(IPAddress.Loopback, port);
            listener.ExclusiveAddressUse = true;
            try
            {
                listener.Start(32);
                Background(AcceptLoop);
            }
            catch { listener.Stop(); throw; }
        }

        public void Snapshot(out int spare, out int players, out bool live)
        {
            lock (gate) { spare = standby; players = active; live = !stopping; }
        }

        // A bounded worker per connected socket. Once paired, each worker
        // owns one read direction and makes a blocking, back-pressured write.
        static void Background(ThreadStart action)
        {
            var worker = new Thread(action, 256 * 1024);
            worker.IsBackground = true;
            worker.Start();
        }
        void AcceptLoop()
        {
            try
            {
                while (!stopping)
                {
                    var client = listener.AcceptTcpClient();
                    lock (gate)
                    {
                        if (stopping || sockets.Count >= MaxSockets) { client.Close(); continue; }
                        sockets.Add(client);
                    }
                    Background(delegate { Serve(client); });
                }
            }
            catch (SocketException) { }
            catch (ObjectDisposedException) { }
            catch (InvalidOperationException) { }
            finally { Dispose(); }
        }

        static string RandomHex(int count)
        {
            var bytes = new byte[count];
            using (var rng = RandomNumberGenerator.Create()) rng.GetBytes(bytes);
            return Hex(bytes);
        }
        static string Hex(byte[] bytes)
        {
            return BitConverter.ToString(bytes).Replace("-", "").ToLowerInvariant();
        }
        bool Authenticated(string input, string nonce)
        {
            if (input.Length != 71 || !input.StartsWith("HOST21 ", StringComparison.Ordinal)) return false;
            using (var hmac = new HMACSHA256(Encoding.ASCII.GetBytes(Code)))
            {
                string digest = Hex(hmac.ComputeHash(Encoding.ASCII.GetBytes(nonce)));
                int diff = 0;
                for (int i = 0; i < digest.Length; i++) diff |= digest[i] ^ input[7 + i];
                return diff == 0;
            }
        }
        void Serve(TcpClient client)
        {
            try
            {
                var wire = new Wire(client);
                string nonce = RandomHex(16);
                wire.Send("ROOM21 " + nonce);
                int size = wire.Read(96, 6000);
                string command = Encoding.ASCII.GetString(wire.Data, 4, size);
                if (command == "JOIN21") ServeGuest(wire);
                else if (Authenticated(command, nonce)) ServeHost(wire);
                else wire.Send("ERR21 code");
            }
            catch (IOException) { }
            catch (SocketException) { }
            catch (ObjectDisposedException) { }
            catch (InvalidOperationException) { }
            finally
            {
                lock (gate) sockets.Remove(client);
                client.Close();
            }
        }

        void ServeGuest(Wire wire)
        {
            var ticket = new Guest { Wire = wire };
            Pair pair = null;
            bool busy = false;
            try
            {
                lock (gate)
                {
                    if (stopping) return;
                    busy = active + waiting.Count >= MaxPlayers;
                    if (!busy)
                    {
                        waiting.Add(ticket);
                        try
                        {
                            var elapsed = Stopwatch.StartNew();
                            while (!stopping && ticket.Match == null)
                            {
                                int left = 5000 - (int)elapsed.ElapsedMilliseconds;
                                if (left <= 0) break;
                                // A player cannot send game data before the challenge.
                                if (wire.CanRead(0)) return;
                                Monitor.Wait(gate, Math.Min(left, 100));
                            }
                            pair = ticket.Match;
                        }
                        finally { waiting.Remove(ticket); }
                    }
                }
                if (pair == null)
                {
                    if (!stopping) wire.Send(busy ? "ERR21 busy" : "ERR21 offline");
                    return;
                }
                lock (gate)
                {
                    while (!stopping && !pair.Ended && !pair.Ready) Monitor.Wait(gate);
                    if (stopping || pair.Ended) return;
                }
                Transfer(pair.Guest, pair.Host, true);
            }
            finally { if (pair != null) End(pair); }
        }

        void ServeHost(Wire wire)
        {
            bool busy;
            lock (gate)
            {
                if (stopping) return;
                busy = standby >= MaxStandby;
                if (!busy) standby++;
            }
            if (busy) { wire.Send("ERR21 busy"); return; }
            Pair pair = null;
            try
            {
                try
                {
                    wire.Send("OK21");
                    var heartbeat = Stopwatch.StartNew();
                    while (!stopping)
                    {
                        if (heartbeat.ElapsedMilliseconds > 11500) return;
                        if (wire.CanRead(60))
                        {
                            if (!wire.IsPing(wire.Read(6, 2200))) return;
                            heartbeat.Restart();
                        }
                        lock (gate)
                        {
                            if (stopping || waiting.Count == 0 || active >= MaxPlayers) continue;
                            var guest = waiting[0];
                            waiting.RemoveAt(0);
                            pair = new Pair { Host = wire, Guest = guest.Wire };
                            guest.Match = pair;
                            active++;
                            standby--;
                            Monitor.PulseAll(gate);
                            break;
                        }
                    }
                }
                finally { if (pair == null) lock (gate) standby--; }
                if (pair == null || stopping) return;
                wire.Send("START21");
                int length;
                // PING21 may already have been in flight when START21 left.
                var timer = Stopwatch.StartNew();
                do
                {
                    int left = 5500 - (int)timer.ElapsedMilliseconds;
                    if (left <= 0) return;
                    length = wire.Read(256, left);
                } while (wire.IsPing(length));
                if (!GameFrame.IsChallenge(wire.Data, length)) return;
                pair.Guest.Write(wire.Data, length);
                length = pair.Guest.Read(1199, 8500);
                if (!GameFrame.IsLogin(pair.Guest.Data, length)) return;
                wire.Write(pair.Guest.Data, length);
                lock (gate)
                {
                    pair.Ready = true;
                    Monitor.PulseAll(gate);
                }
                Transfer(pair.Host, pair.Guest, false);
            }
            finally { if (pair != null) End(pair); }
        }

        void Transfer(Wire from, Wire to, bool fromGuest)
        {
            while (!stopping)
            {
                int size = from.Read(Wire.MaxSize, 20000);
                if (!GameFrame.IsGamePacket(from.Data, size, fromGuest)) return;
                to.Write(from.Data, size);
            }
        }
        void End(Pair pair)
        {
            lock (gate)
            {
                if (pair.Ended) return;
                active--;
                pair.Ended = true;
                Monitor.PulseAll(gate);
            }
            pair.Host.Close();
            pair.Guest.Close();
        }

        public void Dispose()
        {
            TcpClient[] copy;
            lock (gate)
            {
                if (stopping) return;
                stopping = true;
                copy = new TcpClient[sockets.Count];
                sockets.CopyTo(copy);
                Monitor.PulseAll(gate);
            }
            listener.Stop();
            foreach (var socket in copy) socket.Close();
        }
    }

    sealed class Wire
    {
        public const int MaxSize = 45000;
        public readonly byte[] Data = new byte[MaxSize + 4];
        readonly TcpClient client;
        readonly Socket socket;
        readonly NetworkStream stream;
        public Wire(TcpClient connection)
        {
            client = connection;
            socket = connection.Client;
            client.NoDelay = true;
            client.SendTimeout = 5000;
            stream = client.GetStream();
        }
        public void Close() { client.Close(); }
        public bool CanRead(int milliseconds)
        {
            return socket.Poll(milliseconds * 1000, SelectMode.SelectRead);
        }
        public void Send(string message)
        {
            byte[] frame = new byte[4 + message.Length];
            frame[0] = (byte)message.Length;
            Encoding.ASCII.GetBytes(message, 0, message.Length, frame, 4);
            Write(frame, message.Length);
        }
        public void Write(byte[] frame, int count)
        {
            stream.Write(frame, 0, count + 4);
        }
        public int Read(int limit, int milliseconds)
        {
            var timer = Stopwatch.StartNew();
            int offset = 0, end = 4;
            for (;;)
            {
                while (offset < end)
                {
                    int remaining = milliseconds - (int)timer.ElapsedMilliseconds;
                    if (remaining <= 0) throw new IOException();
                    stream.ReadTimeout = remaining;
                    int n = stream.Read(Data, offset, end - offset);
                    if (n < 1) throw new EndOfStreamException();
                    offset += n;
                }
                if (end != 4) return end - 4;
                int length = BitConverter.ToInt32(Data, 0);
                if (length <= 0 || length > limit) throw new IOException();
                end = 4 + length;
            }
        }
        public bool IsPing(int size)
        {
            return size == 6 && Encoding.ASCII.GetString(Data, 4, size) == "PING21";
        }
    }

    // Parse only the untyped Godot 4 Variant array envelope and the initial
    // room handshake. Never instantiate serialized objects or interpret paths.
    static class GameFrame
    {
        const int ArrayType = 28, StringType = 4, IntType = 2;
        static int Int(byte[] b, int pos) { return BitConverter.ToInt32(b, pos); }
        static bool Text(byte[] b, int end, ref int pos, int length, string literal, bool hex)
        {
            if (end - pos < 8 || Int(b,pos) != StringType) return false;
            int size = Int(b,pos + 4);
            pos += 8;
            if (size < 0 || size > end-pos || (length >= 0 && size != length)) return false;
            for (int i = 0; i < size; i++)
            {
                byte c = b[pos+i];
                if (literal != null && literal[i] != c) return false;
                if (hex && !(c >= '0' && c <= '9') && !(c >= 'a' && c <= 'f')) return false;
            }
            pos += (size + 3) & ~3;
            return pos <= end;
        }
        // Keep the room's original random challenge and the negotiated feature suffix.
        // Newer peers append the supported versions in descending order (link.gd).
        static readonly string[] Versions = { "41", "40", "39", "37", "36", "35", "34", "31", "30" };
        static readonly string Capabilities = "-" + String.Join("-", Versions);
        static bool ChallengeText(byte[] b, int end, ref int pos)
        {
            int start = pos;
            if (!Text(b, end, ref pos, -1, null, false)) return false;
            int length = Int(b, start + 4);
            if (length < 36 || length > 36 + Capabilities.Length) return false;
            for (int i = start + 8; i < start + 44; i++)
            {
                byte c = b[i];
                if (!(c >= '0' && c <= '9') && !(c >= 'a' && c <= 'f')) return false;
            }
            if (length == 36) return true;
            string suffix = Encoding.ASCII.GetString(b, start + 44, length - 36);
            return suffix[0] == '-' && Capabilities.EndsWith(suffix, StringComparison.Ordinal);
        }
        static bool LoginText(byte[] b, int end, ref int pos)
        {
            int start = pos;
            if (!Text(b, end, ref pos, -1, null, false)) return false;
            int length = Int(b, start + 4);
            if (length != 5 && length != 7) return false;
            string command = Encoding.ASCII.GetString(b, start + 8, length);
            return command == "login" || (length == 7 && command.StartsWith("login", StringComparison.Ordinal)
                && Array.IndexOf(Versions, command.Substring(5)) >= 0);
        }
        public static bool IsChallenge(byte[] b, int size)
        {
            int pos = 12, end = size + 4;
            return size >= 8 && Int(b,4) == ArrayType && Int(b,8) == 2
                && Text(b,end,ref pos,8,"house-14",false)
                && ChallengeText(b,end,ref pos) && pos == end;
        }
        public static bool IsLogin(byte[] b, int size)
        {
            int pos = 12, end = size + 4;
            if (size < 8 || Int(b,4) != ArrayType || Int(b,8) != 5
                || !LoginText(b,end,ref pos)
                || !Text(b,end,ref pos,64,null,true)
                || !Text(b,end,ref pos,-1,null,false)
                || end-pos < 8 || Int(b,pos) != IntType) return false;
            pos += 8;
            return Text(b,end,ref pos,64,null,true) && pos == end;
        }
        public static bool IsGamePacket(byte[] b, int size, bool fromGuest)
        {
            // Only relay bounded frames. The game validates player IDs, room state
            // and contents. The bridge never inflates data or deserializes objects.
            int count = fromGuest ? 1 : RoomRelay.MaxPlayers + 1;
            switch (b[4])
            {
                case 249: // Legacy fixed-size motion.
                    return size >= 14 && size <= 1 + 13 * count && (size - 1) % 13 == 0;
                case 248: // Variable motion records (network/motion.gd).
                    return size >= 4 && size <= 1 + 11 * count;
                case 247: // Expedition movement.
                    return size >= 18 && size <= 1 + 17 * count && (size - 1) % 17 == 0;
                case 246: // Compressed Godot array (network/wire.gd).
                    if (size < 4) return false;
                    int expanded = b[5] | b[6] << 8;
                    return expanded >= 320 && expanded <= Wire.MaxSize && size < expanded;
                case 245: // Motion plus at most six durability deltas per peer.
                    return size >= 12 && size <= 1 + (11 + 2 + 6 * 9) * count;
            }
            if (size < 20 || (size & 3) != 0 || Int(b,4) != ArrayType || Int(b,8) < 1) return false;
            int tag = Int(b,12);
            if (tag != StringType && tag != 21) return false; // String or StringName
            int length = Int(b,16);
            return length > 0 && length <= 64 && length <= size-16;
        }
    }
}
