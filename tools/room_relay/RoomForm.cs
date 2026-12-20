using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Forms;
using System.Reflection;

[assembly: AssemblyTitle("地下工厂 · 房间中转")]
[assembly: AssemblyProduct("地下工厂联机")]
[assembly: AssemblyVersion("21.0.0.0")]

namespace Room21
{
    static class Program
    {
        [STAThread]
        static int Main(string[] args)
        {
            if (args.Length != 0)
            {
                int port;
                if (args.Length != 3 || args[0] != "--local-test" ||
                    !int.TryParse(args[1], out port) || port < 1 || port > 65535) return 2;
                // For the isolated loopback QA harness only. Never overwrite an
                // existing file, and expire if the test runner stops responding.
                try
                {
                    string path = args[2];
                    if (path.Length < 4 || path[1] != ':' || !Path.IsPathRooted(path)) return 2;
                    using (var bridge = new RoomRelay(port))
                    {
                        using (var f = new FileStream(path, FileMode.CreateNew, FileAccess.Write, FileShare.None))
                        {
                            byte[] bytes = Encoding.ASCII.GetBytes(bridge.Code);
                            f.Write(bytes, 0, bytes.Length);
                        }
                        var elapsed = Stopwatch.StartNew();
                        while (File.Exists(path) && elapsed.Elapsed.TotalMinutes < 15) Thread.Sleep(150);
                    }
                    return 0;
                }
                catch (Exception) { return 3; }
            }
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.Run(new RoomForm());
            return 0;
        }
    }

    sealed class RoomForm : Form
    {
        readonly Color cream = Color.FromArgb(255,226,173);
        readonly Color mint = Color.FromArgb(151,235,211);
        readonly Color ink = Color.FromArgb(17,27,43);
        readonly Color panel = Color.FromArgb(29,44,63);
        readonly Color soft = Color.FromArgb(177,196,218);
        readonly Color paper = Color.FromArgb(234,240,251);
        readonly Color warn = Color.FromArgb(255,162,142);
        readonly System.Windows.Forms.Timer clock = new System.Windows.Forms.Timer();
        NumericUpDown port;
        Button toggle, copyCode, copyAddress;
        Label state, code, address, hint, devices;
        RoomRelay server;
        DateTime quietUntil;

        public RoomForm()
        {
            Text = "地下工厂  ·  房间中转";
            Font = new Font("Microsoft YaHei UI", 10F);
            BackColor = ink;
            ForeColor = paper;
            StartPosition = FormStartPosition.CenterScreen;
            FormBorderStyle = FormBorderStyle.FixedSingle;
            MaximizeBox = false;
            ClientSize = new Size(540, 462);
            AutoScaleDimensions = new SizeF(96,96);
            AutoScaleMode = AutoScaleMode.Dpi;

            Title(this,24,14,258,42,"房间中转",19F,cream,true);
            state = Title(this,265,23,250,26,"",11F,mint,true);
            state.TextAlign = ContentAlignment.MiddleRight;
            devices = Title(this,24,55,488,28,"手机当房主，电脑运行樱花穿透。",10F,soft,false);

            var box = new Panel { Bounds = new Rectangle(24,94,492,175), BackColor = panel };
            Controls.Add(box);
            Title(box,16,12,96,34,"本地端口",10F,soft,false);
            port = new NumericUpDown {
                Bounds = new Rectangle(119,16,128,30), BackColor = ink, ForeColor = paper,
                Font = new Font("Consolas",14F), Maximum = 65535, Minimum = 1, Value = 24567
            };
            box.Controls.Add(port);
            toggle = Clicker(box,350,11,122,"开启中转",cream);
            toggle.Click += delegate { if (server == null) StartRelay(); else StopRelay(); };
            Title(box,16,62,105,34,"TCP 地址",10F,soft,false);
            address = Title(box,119,62,225,34,"",13F,paper,false);
            address.Font = new Font("Consolas",13F);
            copyAddress = Clicker(box,350,60,122,"复制地址",soft);
            copyAddress.Click += delegate { Copy(address.Text,"已复制本地地址"); };
            Title(box,16,114,105,40,"房主配对码",10F,cream,true);
            code = Title(box,119,114,225,40,"",16F,mint,true);
            code.Font = new Font("Consolas",18F,FontStyle.Bold);
            copyCode = Clicker(box,350,115,122,"复制配对码",mint);
            copyCode.Click += delegate { if (server != null) Copy(server.Code,"配对码已复制，只发给手机房主"); };

            hint = Title(this,25,278,490,28,"",10F,soft,false);
            Title(this,25,316,495,25,"1   电脑在樱花穿透里新建 TCP 隧道，填入上方本地地址。",10F,paper,false);
            Title(this,25,346,495,25,"2   手机创建房间，选「电脑中转」，填公网地址和配对码。",10F,paper,false);
            Title(this,25,376,495,25,"3   队员填樱花公网地址加入房间，无需配对码。",10F,paper,false);
            Title(this,25,418,495,26,"保持隧道及本窗口运行。停止或关闭中转后，队员将断开。",9.5F,soft,false);
            port.ValueChanged += delegate { UpdateAddress(); };
            clock.Interval = 400;
            clock.Tick += delegate { RefreshState(); };
            Shown += delegate { UpdateAddress(); StartRelay(); clock.Start(); };
            FormClosed += delegate { clock.Stop(); clock.Dispose(); if (server != null) server.Dispose(); };
        }
        Label Title(Control parent,int x,int y,int w,int h,string title,float size,Color fg,bool bold)
        {
            var label = new Label {
                Bounds = new Rectangle(x,y,w,h), Text = title, ForeColor = fg, TextAlign = ContentAlignment.MiddleLeft,
                Font = new Font(Font.FontFamily,size,bold ? FontStyle.Bold : FontStyle.Regular), UseMnemonic = false
            };
            parent.Controls.Add(label);
            return label;
        }
        Button Clicker(Control parent,int x,int y,int width,string title,Color bg)
        {
            var b = new Button {
                Text = title, Bounds = new Rectangle(x,y,width,36), Font = new Font(Font,FontStyle.Bold),
                BackColor = bg, ForeColor = ink, Cursor = Cursors.Hand, FlatStyle = FlatStyle.Flat
            };
            b.FlatAppearance.BorderSize = 0;
            parent.Controls.Add(b);
            return b;
        }
        void UpdateAddress()
        {
            address.Text = "127.0.0.1:" + port.Value.ToString("0");
        }
        void StartRelay()
        {
            quietUntil = DateTime.MinValue;
            try
            {
                server = new RoomRelay((int)port.Value);
                string token = server.Code;
                code.Text = token.Substring(0,4)+" "+token.Substring(4,4)+" "+token.Substring(8);
                port.Enabled = false;
                toggle.Text = "停止中转";
                copyCode.Enabled = true;
                RefreshState();
            }
            catch (SocketException)
            {
                StopRelay();
                state.Text = "端口不可用";
                state.ForeColor = warn;
                hint.Text = "请换一个本地端口再开启，并同步修改樱花的本地端口。";
            }
        }
        void StopRelay()
        {
            if (server != null) server.Dispose();
            server = null;
            port.Enabled = true;
            copyCode.Enabled = false;
            code.Text = "—";
            state.Text = "已停止";
            state.ForeColor = soft;
            devices.Text = "手机当房主，电脑运行樱花穿透。";
            toggle.Text = "开启中转";
            hint.Text = "开启中转后生成新的房主配对码。";
            hint.ForeColor = soft;
        }
        void RefreshState()
        {
            if (server == null) return;
            int spare, players;
            bool live;
            server.Snapshot(out spare, out players, out live);
            if (!live) { StopRelay(); return; }
            bool online = spare + players > 0;
            state.Text = online ? "●  房主已连接" : "●  等待手机房主";
            state.ForeColor = online ? mint : cream;
            devices.Text = "本地中转运行中      ·      已连接队员  " + players + " / " + RoomRelay.MaxPlayers;
            if (DateTime.UtcNow >= quietUntil)
            {
                hint.Text = "配对码只发给手机房主，每次开启中转都会更换。";
                hint.ForeColor = soft;
            }
        }
        void Copy(string value, string ok)
        {
            try { Clipboard.SetText(value); hint.Text = ok; hint.ForeColor = mint; }
            catch (ExternalException) { hint.Text = "剪贴板正忙，请稍后重试。"; hint.ForeColor = warn; }
            quietUntil = DateTime.UtcNow.AddSeconds(3);
        }
    }
}
