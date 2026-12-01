// Claude TOPBAR para Windows — a pílula no topo da tela, o balão, a bandeja e o menu.
// Clique na pílula: vai para a sessão. Clique direito: menu. Arraste para mudar de lugar.

using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.Globalization;
using System.Linq;
using System.Threading;
using System.Windows.Forms;

namespace ClaudeTopBar
{
    static class Theme
    {
        public static readonly Color Bg = Color.FromArgb(255, 32, 31, 38);
        public static readonly Color Text = Color.FromArgb(255, 245, 243, 240);
        public static readonly Color Dim = Color.FromArgb(255, 165, 162, 170);
        public static readonly Color Orange = Color.FromArgb(255, 255, 149, 0);
        public static readonly Color Badge = Color.FromArgb(255, 62, 60, 70);
        public static readonly Font TextFont = new Font("Segoe UI Semibold", 10.5f);
        public static readonly Font BadgeFont = new Font("Segoe UI", 8.5f, FontStyle.Bold);
        public static readonly Font TitleFont = new Font("Segoe UI Semibold", 11.5f);
        public static readonly Font BodyFont = new Font("Segoe UI", 9.5f);

        public static GraphicsPath Round(RectangleF r, float rad)
        {
            var p = new GraphicsPath(); float d = rad * 2;
            p.AddArc(r.X, r.Y, d, d, 180, 90); p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
            p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90); p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
            p.CloseFigure(); return p;
        }
    }

    /// Janela sem borda, sempre no topo, que não rouba o foco nem aparece na barra de tarefas.
    class FloatingForm : Form
    {
        public FloatingForm()
        {
            FormBorderStyle = FormBorderStyle.None; ShowInTaskbar = false; TopMost = true;
            StartPosition = FormStartPosition.Manual; BackColor = Color.Magenta; TransparencyKey = Color.Magenta;
            DoubleBuffered = true;
        }
        protected override bool ShowWithoutActivation { get { return true; } }
        protected override CreateParams CreateParams
        {
            get { var cp = base.CreateParams; cp.ExStyle |= 0x80 /*TOOLWINDOW*/ | 0x08000000 /*NOACTIVATE*/ | 0x8 /*TOPMOST*/; return cp; }
        }
    }

    class Pill : FloatingForm
    {
        readonly TopBarApp app;
        Point downAt; Point formAt; bool dragging, pressed;
        public Pill(TopBarApp app)
        {
            this.app = app;
            Height = 38; Width = 200;
            MouseDown += (s, e) => { if (e.Button == MouseButtons.Left) { pressed = true; dragging = false; downAt = Cursor.Position; formAt = Location; } };
            MouseMove += (s, e) =>
            {
                if (!pressed) return;
                var d = new Point(Cursor.Position.X - downAt.X, Cursor.Position.Y - downAt.Y);
                if (Math.Abs(d.X) + Math.Abs(d.Y) > 4) dragging = true;
                if (dragging) Location = new Point(formAt.X + d.X, formAt.Y + d.Y);
            };
            MouseUp += (s, e) =>
            {
                if (e.Button == MouseButtons.Right) { app.ShowMenu(Cursor.Position); return; }
                if (!pressed) return;
                pressed = false;
                if (dragging) { Prefs.Set("pilulaX", Left.ToString()); Prefs.Set("pilulaY", Top.ToString()); }
                else app.Store.BringToFront();
            };
        }

        public void Place()
        {
            var wa = Screen.PrimaryScreen.WorkingArea;
            int x, y;
            if (int.TryParse(Prefs.Get("pilulaX", ""), out x) && int.TryParse(Prefs.Get("pilulaY", ""), out y)) { Left = x; Top = y; }
            else { Left = wa.Left + (wa.Width - Width) / 2; Top = wa.Top + 6; }
        }

        int fixedWidth; string widthKey = "";
        public void Frame(Scene sc, string text, string model)
        {
            int mascotW = 40, h = Height;
            int badgeW = model == "" ? 0 : TextRenderer.MeasureText(model, Theme.BadgeFont).Width + 8;
            int textW = text == "" ? 0 : TextRenderer.MeasureText(text, Theme.TextFont).Width + 4;
            int w = 12 + mascotW + (badgeW > 0 ? 8 + badgeW : 0) + (textW > 0 ? 8 + textW : 0) + 14;
            string key = sc.mood + "|" + (text == "") + "|" + model;
            fixedWidth = key == widthKey ? Math.Max(fixedWidth, w) : w;
            widthKey = key;
            if (Width != fixedWidth)
            {
                int center = Left + Width / 2;
                Width = fixedWidth;
                if (Prefs.Get("pilulaX", "") == "") Left = center - Width / 2;   // continua centralizada
            }
            scene = sc; this.text = text; this.model = model; this.badgeW = badgeW;
            Invalidate();
        }
        Scene scene; string text = "", model = ""; int badgeW;

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics;
            g.SmoothingMode = SmoothingMode.None;   // sem suavizar a borda: evita franja da cor transparente
            g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;
            using (var path = Theme.Round(new RectangleF(0, 0, Width - 1, Height - 1), (Height - 1) / 2f))
            using (var b = new SolidBrush(Theme.Bg)) g.FillPath(b, path);
            if (scene == null) return;
            g.SmoothingMode = SmoothingMode.None;
            g.PixelOffsetMode = PixelOffsetMode.HighQuality;
            Renderer.Draw(g, new RectangleF(12, 3, 40, Height - 6), scene);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            float x = 12 + 40;
            if (badgeW > 0)
            {
                x += 8;
                var r = new RectangleF(x, (Height - 20) / 2f, badgeW, 20);
                using (var p = Theme.Round(r, 6)) using (var b = new SolidBrush(Theme.Badge)) g.FillPath(b, p);
                TextRenderer.DrawText(g, model, Theme.BadgeFont, Rectangle.Round(r), Theme.Text, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter);
                x += badgeW;
            }
            if (text != "")
            {
                x += 8;
                var col = scene.mood == Mood.Waiting ? Theme.Orange : Theme.Text;
                TextRenderer.DrawText(g, text, Theme.TextFont, new Rectangle((int)x, 0, Width - (int)x, Height), col,
                                      TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding);
            }
        }
    }

    /// Balão que desce embaixo da pílula.
    class Card : FloatingForm
    {
        readonly TopBarApp app;
        public string Kind = "";
        string title = "", body = ""; Color titleColor = Theme.Text;
        Action onClick;
        readonly FlowLayoutPanel buttons = new FlowLayoutPanel();
        System.Windows.Forms.Timer anim, autoHide;
        int targetY; double animStart; bool hiding;

        public Card(TopBarApp app)
        {
            this.app = app;
            Width = 400; Height = 86;
            buttons.FlowDirection = FlowDirection.LeftToRight; buttons.BackColor = Theme.Bg;
            buttons.SetBounds(96, 50, 290, 30); buttons.Visible = false;
            Controls.Add(buttons);
            Click += (s, e) =>
            {
                var at = PointToClient(Cursor.Position);
                if (at.X > Width - 30 && at.Y < 30) { HideCard(); return; }   // ✕
                if (onClick != null) { onClick(); HideCard(); }
            };
            anim = new System.Windows.Forms.Timer { Interval = 15 };
            anim.Tick += (s, e) => Animate();
            autoHide = new System.Windows.Forms.Timer();
            autoHide.Tick += (s, e) => { autoHide.Stop(); HideCard(); };
        }

        public void ShowCard(string kind, Form under, string title, string body, Color titleColor,
                             List<KeyValuePair<string, Action>> actions, int hideAfterMs, Action onClick)
        {
            Kind = kind; this.title = title; this.body = body; this.titleColor = titleColor; this.onClick = onClick;
            buttons.Controls.Clear();
            if (actions != null)
                foreach (var a in actions)
                {
                    var act = a.Value;
                    var b = new Button { Text = a.Key, AutoSize = true, FlatStyle = FlatStyle.Flat, ForeColor = Theme.Text, Height = 26,
                                         BackColor = buttons.Controls.Count == 0 ? Color.FromArgb(255, 225, 48, 108) : Theme.Badge, Font = Theme.BodyFont };
                    b.FlatAppearance.BorderSize = 0;
                    b.Click += (s, e) => { act(); HideCard(); };
                    buttons.Controls.Add(b);
                }
            buttons.Visible = actions != null && actions.Count > 0;
            Height = buttons.Visible ? 96 : 76;
            using (var path = Theme.Round(new RectangleF(0, 0, Width, Height), 14)) Region = new Region(path);

            var wa = Screen.FromControl(under).WorkingArea;
            if (under.Visible)
            {
                Left = Math.Min(Math.Max(under.Left + under.Width / 2 - Width / 2, wa.Left + 8), wa.Right - Width - 8);
                targetY = under.Bottom + 8;
            }
            else { Left = wa.Right - Width - 12; targetY = wa.Top + 12; }   // pílula escondida: canto superior direito
            Top = targetY - 14; Opacity = 0; hiding = false;
            if (!Visible) Show();
            animStart = Clock.Mono; anim.Start();
            autoHide.Stop();
            if (hideAfterMs > 0) { autoHide.Interval = hideAfterMs; autoHide.Start(); }
            Invalidate();
        }

        public void HideCard()
        {
            autoHide.Stop();
            if (!Visible) return;
            hiding = true; animStart = Clock.Mono; anim.Start();
        }

        void Animate()
        {
            double k = Math.Min(1, (Clock.Mono - animStart) / (hiding ? 0.2 : 0.32));
            if (hiding)
            {
                Opacity = 1 - k; Top = targetY - (int)(10 * k);
                if (k >= 1) { anim.Stop(); Hide(); }
            }
            else
            {
                double e = 1 + 1.7 * Math.Pow(k - 1, 3) + 0.7 * Math.Pow(k - 1, 2);   // descida com quique
                Opacity = Math.Min(1, k * 1.6); Top = targetY - (int)(14 * (1 - e));
                if (k >= 1) { anim.Stop(); Top = targetY; }
            }
            Invalidate();
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics;
            g.Clear(Theme.Bg);
            g.PixelOffsetMode = PixelOffsetMode.HighQuality;
            Renderer.Draw(g, new RectangleF(14, 14, 70, 50), Words.Scene(app.Store));
            g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;
            TextRenderer.DrawText(g, title, Theme.TitleFont, new Point(94, 12), titleColor);
            TextRenderer.DrawText(g, body, Theme.BodyFont, new Rectangle(95, 36, Width - 110, 20), Theme.Dim, TextFormatFlags.EndEllipsis);
            TextRenderer.DrawText(g, "✕", Theme.BodyFont, new Point(Width - 24, 8), Theme.Dim);
        }

    }

    public class TopBarApp : ApplicationContext
    {
        public readonly SessionStore Store = new SessionStore();
        readonly Pill pill;
        readonly Card card;
        readonly NotifyIcon tray = new NotifyIcon();
        readonly System.Windows.Forms.Timer timer = new System.Windows.Forms.Timer { Interval = 50 };
        double lastInstagram = -100;

        string TextMode { get { return Prefs.Get("texto", "sempre"); } set { Prefs.Set("texto", value); } }
        bool ShowModel { get { return Prefs.Bool("modelo", true); } set { Prefs.SetBool("modelo", value); } }
        bool ShowCards { get { return Prefs.Bool("balao", true); } set { Prefs.SetBool("balao", value); } }
        bool ShowPill { get { return Prefs.Bool("pilula", true); } set { Prefs.SetBool("pilula", value); } }

        public TopBarApp()
        {
            pill = new Pill(this);
            card = new Card(this);
            Store.MoodChanged += MoodChanged;
            Store.Refresh(true);
            pill.Place();
            if (ShowPill) pill.Show();

            tray.Text = "Claude TOPBAR";
            tray.Icon = MakeIcon(new Scene(Mood.Idle, 0, "", ""));
            tray.Visible = true;
            tray.MouseUp += (s, e) =>
            {
                if (e.Button == MouseButtons.Right) ShowMenu(Cursor.Position);
                else Store.BringToFront();
            };
            timer.Tick += (s, e) => Frame();
            timer.Start();
        }

        static Icon MakeIcon(Scene sc)
        {
            using (var bmp = new Bitmap(32, 32))
            {
                using (var g = Graphics.FromImage(bmp)) { g.Clear(Color.Transparent); Renderer.Draw(g, new RectangleF(1, 4, 30, 26), sc); }
                return Icon.FromHandle(bmp.GetHicon());
            }
        }

        Mood trayMood = Mood.Idle;
        void Frame()
        {
            Store.Refresh();
            var sc = Words.Scene(Store);
            string mode = TextMode;
            bool showText = mode == "sempre" || (mode == "ativo" && sc.mood != Mood.Idle);
            string text = showText ? Words.Bar(sc) : "";
            Usage u;
            var info = ShowModel ? Store.Details(out u) : null;
            string model = info != null ? info.ModelName : "";
            if (pill.Visible) pill.Frame(sc, text, model);
            if (card.Visible) card.Invalidate();
            if (sc.mood != trayMood)
            {
                trayMood = sc.mood;
                tray.Text = ("Claude TOPBAR — " + sc.title.TrimEnd('.')).Substring(0, Math.Min(63, ("Claude TOPBAR — " + sc.title.TrimEnd('.')).Length));
            }
            MaybeAskInstagram();
        }

        void MoodChanged(Mood m)
        {
            if (m == Mood.Done && ShowCards)
                card.ShowCard("status", pill, "Claude terminou!", Body(), Theme.Text, null, 7000, Store.BringToFront);
            else if (m == Mood.Waiting && ShowCards)
                card.ShowCard("status", pill, "Claude precisa de você", Body(), Theme.Orange, null, 0, Store.BringToFront);
            else if (card.Kind == "status") card.HideCard();
        }

        string Body()
        {
            var sc = Words.Scene(Store);
            var bits = new List<string> { sc.subtitle };
            Usage u; var i = Store.Details(out u);
            if (i != null) { if (i.Project != "") bits.Add(i.Project); if (i.Model != "") bits.Add(i.ModelName); }
            return string.Join(" · ", bits);
        }

        void MaybeAskInstagram()
        {
            if (Clock.Mono - lastInstagram < 30) return;
            lastInstagram = Clock.Mono;
            if (!Instagram.Due || Store.Mood == Mood.Waiting || card.Visible) return;
            card.ShowCard("instagram", pill, "Curtindo o Claude TOPBAR?",
                "Segue o @" + Instagram.Handle + " no Instagram para mais ferramentas assim.", Theme.Text,
                new List<KeyValuePair<string, Action>> {
                    new KeyValuePair<string, Action>("Seguir", Instagram.Open),
                    new KeyValuePair<string, Action>("Agora não", Instagram.Snooze),
                    new KeyValuePair<string, Action>("Já sigo", Instagram.AlreadyFollowing) },
                0, null);
            Instagram.Snooze();
        }

        // ---------- menu ----------
        public void ShowMenu(Point at)
        {
            var m = new ContextMenuStrip { ShowCheckMargin = true, ShowImageMargin = false };
            var sc = Words.Scene(Store);
            Label(m, sc.title.TrimEnd('.') + " — " + sc.subtitle, true);
            Usage u; var i = Store.Details(out u);
            if (i != null && !i.Empty)
            {
                m.Items.Add(new ToolStripSeparator());
                if (i.Project != "") Label(m, "Projeto: " + i.Project + (i.Branch == "" ? "" : "  ⎇ " + i.Branch), false);
                if (i.Model != "") Label(m, "Modelo: " + i.ModelName + (i.Effort == "" ? "" : " · " + i.Effort), false);
                if (i.Context > 0)
                {
                    if (u != null && u.ContextLimit.HasValue)
                    {
                        double pct = i.Context * 100.0 / u.ContextLimit.Value;
                        Label(m, "Contexto: " + Fmt.Tokens(i.Context) + " / " + Fmt.Tokens(u.ContextLimit.Value) + "  " + Fmt.Meter(pct) + " " + Math.Round(pct) + "%", false);
                    }
                    else Label(m, "Contexto: " + Fmt.Tokens(i.Context), false);
                }
                if (u != null && u.FiveHour != null) Label(m, "Uso 5h: " + Fmt.Meter(u.FiveHour[0]) + " " + Math.Round(u.FiveHour[0]) + "%  ↻ " + Fmt.Until(u.FiveHour[1]), false);
                if (u != null && u.Week != null) Label(m, "Uso semana: " + Fmt.Meter(u.Week[0]) + " " + Math.Round(u.Week[0]) + "%  ↻ " + Fmt.Until(u.Week[1]), false);
            }

            var sessions = Store.All.OrderByDescending(s => s.Updated).ToList();
            if (sessions.Count > 1)
            {
                m.Items.Add(new ToolStripSeparator());
                Label(m, "Acompanhar sessão", true);
                Item(m.Items, "Automático (a que precisar de atenção)", Store.Pinned == null, () => Store.Pinned = null);
                foreach (var s in sessions)
                {
                    string state = s.State == "working" ? "⚒ " + Words.Tool(s.Tool) : s.State == "waiting" ? "⚠ Precisa de você" : s.State == "done" ? "✓ Terminou" : "Pronto";
                    string id = s.Id;
                    Item(m.Items, s.Project + (s.Branch == "" ? "" : "  ⎇ " + s.Branch) + "  —  " + state, Store.Pinned == id, () => Store.Pinned = id);
                }
            }

            m.Items.Add(new ToolStripSeparator());
            Item(m.Items, "Ir para a sessão", false, Store.BringToFront);
            var texts = new ToolStripMenuItem("Texto na pílula");
            Item(texts.DropDownItems, "Sempre", TextMode == "sempre", () => TextMode = "sempre");
            Item(texts.DropDownItems, "Só quando estiver ativo", TextMode == "ativo", () => TextMode = "ativo");
            Item(texts.DropDownItems, "Nunca (só o mascote)", TextMode == "nunca", () => TextMode = "nunca");
            m.Items.Add(texts);
            Item(m.Items, "Mostrar modelo", ShowModel, () => ShowModel = !ShowModel);
            Item(m.Items, "Balão ao terminar / pedir permissão", ShowCards, () => ShowCards = !ShowCards);
            Item(m.Items, "Mostrar a pílula no topo", ShowPill, () => { ShowPill = !ShowPill; if (ShowPill) pill.Show(); else pill.Hide(); });
            Item(m.Items, "Voltar a pílula para o centro", false, () => { Prefs.Set("pilulaX", ""); Prefs.Set("pilulaY", ""); pill.Place(); });
            var prev = new ToolStripMenuItem("Testar animação");
            Item(prev.DropDownItems, "Pronto", false, () => Store.RunPreview(Mood.Idle));
            Item(prev.DropDownItems, "Trabalhando", false, () => Store.RunPreview(Mood.Working));
            Item(prev.DropDownItems, "Precisa de você", false, () => Store.RunPreview(Mood.Waiting));
            Item(prev.DropDownItems, "Feito + bandeira", false, () => Store.RunPreview(Mood.Done));
            m.Items.Add(prev);
            m.Items.Add(new ToolStripSeparator());
            Item(m.Items, "Seguir @" + Instagram.Handle + " no Instagram", false, Instagram.Open);
            Item(m.Items, "Sair do Claude TOPBAR", false, () => { tray.Visible = false; Application.Exit(); });
            m.Closed += (s, e) => m.Dispose();
            m.Show(at);
        }

        static void Label(ContextMenuStrip m, string text, bool bold)
        {
            var it = new ToolStripMenuItem(text) { Enabled = false };
            if (bold) it.Font = new Font(it.Font, FontStyle.Bold);
            m.Items.Add(it);
        }
        static void Item(ToolStripItemCollection items, string text, bool check, Action run)
        {
            var it = new ToolStripMenuItem(text) { Checked = check };
            it.Click += (s, e) => run();
            items.Add(it);
        }
    }

    static class Program
    {
        [STAThread]
        static int Main(string[] args)
        {
            if (args.Length > 0 && args[0] == "--instalar-hooks") return Setup.Install(args.Length > 1 ? args[1] : null);
            if (args.Length > 0 && args[0] == "--remover-hooks") return Setup.Uninstall();

            bool first;
            using (new Mutex(true, "ClaudeTopBar.Unica", out first))
            {
                if (!first) return 0;   // já está rodando
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                Application.Run(new TopBarApp());
            }
            return 0;
        }
    }
}
