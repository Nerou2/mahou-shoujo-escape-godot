"""Isolated loopback test. Run tests.ps1 from PowerShell."""

import hashlib
import hmac
import re
import socket
import struct
import sys
import time
from pathlib import Path

PORT = int(sys.argv[1])
CODE = Path(sys.argv[2]).read_bytes()
assert re.fullmatch(b"[0-9A-F]{12}", CODE)


def u(*values):
    return struct.pack("<" + "I" * len(values), *values)


def frame(payload):
    return u(len(payload)) + payload


def cmd(s, payload):
    s.sendall(frame(payload))


def take(s, length):
    result = b""
    while len(result) < length:
        part = s.recv(length - len(result))
        if not part:
            raise EOFError()
        result += part
    return result


def read(s):
    length = struct.unpack("<I", take(s, 4))[0]
    assert length <= 45000
    return take(s, length)


def null(s):
    try:
        b = s.recv(128)
        assert b == b"", "unexpected relay data"
    except ConnectionResetError:
        pass
    finally:
        s.close()


def connect():
    s = socket.create_connection(("127.0.0.1", PORT), timeout=8)
    header = read(s)
    assert re.fullmatch(b"ROOM21 [0-9a-f]{32}", header)
    return s, header[7:]


def sign(nonce):
    return b"HOST21 " + hmac.new(CODE, nonce, hashlib.sha256).hexdigest().encode("ascii")


def host(ok=True):
    s, n = connect()
    cmd(s, sign(n))
    assert read(s) == (b"OK21" if ok else b"ERR21 busy")
    if not ok:
        null(s)
    return s


def join():
    s, _ = connect()
    cmd(s, b"JOIN21")
    return s


def text(msg):
    if isinstance(msg, str):
        msg = msg.encode("utf8")
    return u(4, len(msg)) + msg + bytes((-len(msg)) % 4)


def variant(*args):
    return u(28, len(args)) + b"".join(u(2, x) if isinstance(x, int) else text(x) for x in args)


HELLO = variant("house-14", "f" * 36 + "-41-40-39-37-36-35-34-31-30")
LOGIN = variant("login41", "a" * 64, "房间队员", 6, "a" * 64)


def pair():
    h = host()
    g = join()
    assert read(h) == b"START21"
    h.sendall(frame(b"PING21") + frame(HELLO))
    assert read(g) == HELLO
    packet = frame(LOGIN)
    g.sendall(packet[:3])
    g.sendall(packet[3:31])
    g.sendall(packet[31:])
    assert read(h) == LOGIN
    ping = variant("ping", 23456)
    pong = variant("pong", 23456)
    h.sendall(frame(pong) * 3)
    assert [read(g) for _ in range(3)] == [pong] * 3
    cmd(g, ping)
    assert read(h) == ping
    return h, g


def burst():
    import select

    guests = [join() for _ in range(15)]
    started = time.monotonic()
    active = []
    for i in range(15):
        time.sleep(0.18)
        h = host()
        assert read(h) == b"START21"
        cmd(h, HELLO)
        matched = select.select(guests, [], [], 2)[0]
        assert len(matched) == 1
        g = matched[0]
        guests.remove(g)
        assert read(g) == HELLO
        cmd(g, LOGIN)
        assert read(h) == LOGIN
        active.append((h, g))
    elapsed = time.monotonic() - started
    assert elapsed < 4.95
    spare = host()
    other = host()
    spare.close()
    time.sleep(0.3)
    spare = host()
    for idx, (h, g) in enumerate(active):
        cmd(g, variant("ping", idx))
        assert read(h) == variant("ping", idx)
        h.close()
        null(g)
    g = join()
    matched = select.select([spare, other], [], [], 2)[0]
    assert len(matched) == 1 and read(matched[0]) == b"START21"
    cmd(matched[0], HELLO)
    assert read(g) == HELLO
    cmd(g, LOGIN)
    assert read(matched[0]) == LOGIN
    g.close()
    null(matched[0])
    other.close()
    spare.close()
    print(
        f"PASS fifteen queued guests paired in {elapsed:.2f}s, standby reconnect and replenishment"
    )
    time.sleep(0.25)


def run():
    begin = time.monotonic()
    s, n = connect()
    cmd(s, b"HOST21 " + b"0" * 64)
    assert read(s) == b"ERR21 code"
    null(s)
    s, n2 = connect()
    assert n2 != n
    cmd(s, sign(n))
    assert read(s) == b"ERR21 code"
    null(s)
    print("PASS random challenge, HMAC rejection and anti-replay")
    g = join()
    t = time.monotonic()
    assert read(g) == b"ERR21 offline"
    assert 4.7 < time.monotonic() - t < 6.5
    null(g)
    print("PASS guest timeout")
    h1 = host()
    h2 = host()
    cmd(h1, b"PING21")
    cmd(h2, b"PING21")
    host(False)
    h1.close()
    h2.close()
    time.sleep(0.25)
    print("PASS two standby slots, no response to heartbeats, excess rejected")
    g = join()
    time.sleep(0.22)
    h = host()
    assert read(h) == b"START21"
    cmd(h, b"not-a-game " + b"house-14")
    null(g)
    null(h)
    print("PASS late host, invalid challenge rejected")
    h = host()
    g = join()
    assert read(h) == b"START21"
    cmd(h, HELLO)
    assert read(g) == HELLO
    cmd(g, variant("login", "b" * 64, "", 3, "not-ticket"))
    null(h)
    null(g)
    print("PASS malformed player login rejected")
    h, g = pair()
    motion = bytes([249]) + bytes(range(13))
    cmd(g, motion)
    assert read(h) == motion
    motion = bytes([249]) + bytes(range(104))
    cmd(h, motion)
    assert read(g) == motion
    for packet in (
        bytes([248, 32, 0, 0]),
        bytes([247, 1]) + bytes(16),
        bytes([245, 0, 1]) + bytes(9),
        bytes([246, 64, 1]) + bytes(50),
    ):
        cmd(h, packet)
        assert read(g) == packet
        cmd(g, packet)
        assert read(h) == packet
    for width, tag in [(13, 249), (17, 247)]:
        packet = bytes([tag]) + bytes(width * 16)
        cmd(h, packet)
        assert read(g) == packet
    big = variant("data", b"Z" * 44972)
    assert len(big) == 45000
    cmd(h, big)
    assert read(g) == big
    g.sendall(u(45001))
    null(h)
    null(g)
    print("PASS game frames, split reads, concatenated packets and size limit")
    h, g = pair()
    cmd(g, b"wrong data")
    null(h)
    null(g)
    print("PASS reject non-game traffic after login")
    pairs = [pair() for _ in range(15)]
    extra = join()
    assert read(extra) == b"ERR21 busy"
    null(extra)
    for i, (h, g) in enumerate(pairs):
        cmd(g, variant("ping", i + 65536))
    for i, (h, g) in enumerate(pairs):
        assert read(h) == variant("ping", i + 65536)
    pairs[2][0].close()
    null(pairs[2][1])
    pairs[2] = pair()
    for h, g in pairs:
        g.close()
        null(h)
    print("PASS fifteen isolated pairs, sixteenth rejected, quick reconnect")
    burst()
    h = host()
    for _ in range(4):
        time.sleep(3)
        cmd(h, b"PING21")
    g = join()
    assert read(h) == b"START21"
    h.close()
    null(g)
    print("PASS keep alive for 12 seconds")
    h = host()
    h.settimeout(14)
    null(h)
    print("PASS dead standby reclaimed")
    print("BRIDGE_PASS %.2fs" % (time.monotonic() - begin))


if "--burst" in sys.argv:
    burst()
else:
    run()
