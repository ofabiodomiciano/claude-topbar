// Claude TOPBAR para Windows — desenho e animação do mascote (porte de Sources/Mascot.swift).
// Mascote e animações originais: touchbar-claude, de Janelle Tan (MIT).
// Escrito em C# 5 para compilar com o csc.exe que já vem no Windows.

using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;

namespace ClaudeTopBar
{
    public enum Mood { Idle, Working, Waiting, Done }

    public struct ArmPose { public float dx, dy, rot; }
    public enum EyeStyle { Normal, Happy }

    public class Pose
    {
        public float gx, gy, bodyDX, bodyDY, bodyRot, bodySY = 1;
        public float eyeDX, eyeDY, blink = 1;
        public EyeStyle eyes = EyeStyle.Normal;
        public ArmPose lArm, rArm;
        public float[] legRot = new float[4], legSY = { 1, 1, 1, 1 }, legLift = new float[4];
        public bool rArmHidden, legHipPivot;
        public float rArmReach, legUpperDX;
    }

    public class Scene
    {
        public Mood mood; public double t; public string title, subtitle;
        public Scene(Mood m, double t, string title, string subtitle) { mood = m; this.t = t; this.title = title; this.subtitle = subtitle; }
    }

    static class G
    {
        public static readonly RectangleF body = new RectangleF(11, 0, 85, 60);
        public static readonly RectangleF lArm = new RectangleF(0, 22, 22, 22);
        public static readonly RectangleF rArm = new RectangleF(85, 22, 22, 22);
        public static readonly PointF lPivot = new PointF(11, 33), rPivot = new PointF(96, 33);
        public static readonly float[] eyeX = { 20, 76 };
        public const float eyeY = 12, eyeSize = 11;
        public static readonly float[] legX = { 11, 32, 64, 85 };
        public const float legW = 11, hip = 60, ground = 86;
        public static readonly PointF bodyPivot = new PointF(53.5f, 60);
        public const float viewTop = -21, viewUnits = 110;
    }

    static class C
    {
        static Color Rgb(int v) { return Color.FromArgb(255, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF); }
        public static readonly Color clay = Rgb(0xD97757), eye = Rgb(0x2A1B16), wood = Rgb(0x8A5A3B);
        public static readonly Color steel = Rgb(0xA7AFB8), steelDark = Rgb(0x7D858F), gold = Rgb(0xF2C14E);
        public static readonly Color flagDark = Rgb(0x4A4A4A), paper = Rgb(0xF4F1EA), white = Rgb(0xFFFFFF);
        public static readonly Color[] confetti = { Rgb(0xD97757), Rgb(0xC46686), Rgb(0x6A9BCC) };
    }

    public static class Renderer
    {
        // ---------- helpers ----------
        static double Clamp01(double x) { return Math.Min(1, Math.Max(0, x)); }
        static double Seg(double t, double a, double b) { return Clamp01((t - a) / (b - a)); }
        static double P2Out(double x) { return 1 - (1 - x) * (1 - x); }
        static double P2InOut(double x) { return x < 0.5 ? 2 * x * x : 1 - Math.Pow(-2 * x + 2, 2) / 2; }
        static double P3In(double x) { return x * x * x; }
        static double P1InOut(double x) { return P2InOut(x) * 0.5 + x * 0.5; }
        static double SineOut(double x) { return Math.Sin(x * Math.PI / 2); }
        static double Lerp(double a, double b, double k) { return a + (b - a) * k; }
        static double Fmod(double a, double b) { double r = a % b; return r < 0 ? r + b : r; }

        class LCG
        {
            ulong s;
            public LCG(int seed) { unchecked { s = (ulong)(seed * 2654435761L + 1013904223L) | 1UL; } }
            public double Next() { unchecked { s = s * 6364136223846793005UL + 1442695040888963407UL; } return (double)((s >> 33) & 0xFFFFFF) / 0xFFFFFF; }
        }

        // ---------- poses ----------
        static void Breathe(Pose p, double t)
        {
            double b = Math.Sin(t * 2 * Math.PI / 2.8);
            p.bodySY = 1 + 0.02f * (float)b; p.lArm.dy -= 0.7f * (float)b; p.rArm.dy -= 0.7f * (float)b;
        }
        static void Blink(Pose p, double t)
        {
            double bt = Fmod(t, 3.7);
            if (bt > 3.56 || ((int)(t / 3.7) % 3 == 2 && bt > 3.30 && bt < 3.42)) p.blink = 0.15f;
        }
        static void Lean(Pose p, double k)
        {
            float a = (float)Math.Abs(k), s = k < 0 ? -1 : 1;
            p.eyeDX += 3 * s * a; p.bodyRot += 3 * s * a; p.bodyDX += 3 * s * a; p.bodyDY -= 5 * a;
            float[] rot = k < 0 ? new float[] { -7, -8, -8, -9 } : new float[] { 9, 8, 8, 7 };
            float[] sy = k < 0 ? new float[] { 0.35f, 0.3f, 0.2f, 0.15f } : new float[] { 0.15f, 0.2f, 0.3f, 0.35f };
            for (int i = 0; i < 4; i++) { p.legRot[i] += rot[i] * a; p.legSY[i] += sy[i] * a; }
        }

        const double lookDur = 3.4, walkDur = 1.5, restDur = 0.6, restAfter = 1.8;
        const float walkDist = 70;
        static readonly double idleHalf = restDur + lookDur + walkDur + restAfter;

        static Pose IdlePose(double t)
        {
            var p = new Pose();
            double lt = Fmod(t, idleHalf * 2);
            bool back = lt >= idleHalf;
            double u = back ? lt - idleHalf : lt;
            float dir = back ? -1 : 1;
            if (u < restDur) { Breathe(p, u); Blink(p, t); return p; }
            double v = u - restDur;
            if (v < lookDur)
            {
                double k;
                if (v < 1.0) k = -P2Out(Seg(v, 0, 0.35));
                else if (v < 2.0) k = Lerp(-1, 1, P2InOut(Seg(v, 1.0, 1.35)));
                else k = 1 - P2Out(Seg(v, 2.0, 2.3));
                Lean(p, k);
                if (v < 2.3) Blink(p, t);
                if (v >= 2.3) p.eyeDY = (float)(4 * P2Out(Seg(v, 2.3, 2.45)));
                if (v >= 2.55 && v < 2.65)
                {
                    float c = (float)P3In(Seg(v, 2.55, 2.65));
                    p.bodyDY = 8 * c; p.lArm.dy = 4 * c; p.rArm.dy = 4 * c;
                }
                else if (v >= 2.65 && v < 3.15)
                {
                    double h = v < 2.9 ? SineOut(Seg(v, 2.65, 2.9)) : 1 - P3In(Seg(v, 2.9, 3.15));
                    p.gy = (float)(-14 * h);
                }
                else if (v >= 3.15)
                {
                    float c = (float)P2Out(Seg(v, 3.15, 3.4));
                    p.bodyDY = 9 * c; p.lArm.dy = -2 * c; p.rArm.dy = -2 * c;
                    p.legHipPivot = true; p.eyeDY = 4 * (1 - c); p.eyeDX = 4 * dir * c;
                }
                return p;
            }
            double w = v - lookDur;
            if (w < walkDur)
            {
                p.legHipPivot = true;
                double phase = w / 0.26 * 2 * Math.PI;
                double stand = Seg(w, walkDur - 0.2, walkDur);
                double low = 9 * (1 - P2Out(stand));
                p.bodyDY = (float)(low + 1.5 * Math.Abs(Math.Sin(phase)) * (1 - stand));
                p.eyeDX = 4 * dir;
                for (int i = 0; i < 4; i++)
                {
                    double s = Math.Sin(phase + (i % 2 == 0 ? 0 : Math.PI)) * (1 - stand);
                    p.legLift[i] = (float)low + (s > 0.15 ? 7 : 0);
                }
                p.lArm.dy = (float)(-2 * (1 - stand)); p.rArm.dy = p.lArm.dy;
            }
            else { Breathe(p, w - walkDur); Blink(p, t); }
            return p;
        }

        const double hammerPeriod = 0.72, hammerImpact = 0.58;
        static double HammerAngle(double u)
        {
            if (u < 0.34) return Lerp(95, -35, P2Out(u / 0.34));
            if (u < 0.48) return -35 - 5 * Math.Sin(Math.PI * (u - 0.34) / 0.14);
            if (u < hammerImpact) return Lerp(-35, 95, P3In((u - 0.48) / 0.10));
            return 95 - 10 * Math.Sin(Math.PI * (u - hammerImpact) / (hammerPeriod - hammerImpact));
        }
        static Pose WorkingPose(double t)
        {
            var p = new Pose();
            double u = Fmod(t, hammerPeriod), ang = HammerAngle(u);
            p.rArm.rot = (float)ang;
            p.bodyRot = (float)((ang - 30) / 65 * 2.5);
            p.bodyDX = (float)((ang - 30) / 65 * 1.5);
            if (u >= hammerImpact)
            {
                float k = (float)(1 - (u - hammerImpact) / (hammerPeriod - hammerImpact));
                p.bodySY = 1 - 0.05f * k; p.lArm.dy = 2 * k;
            }
            p.eyeDX = 3; p.rArmReach = 11;
            for (int i = 0; i < 4; i++) p.legRot[i] = p.bodyRot * 0.8f;
            return p;
        }
        static Pose WaitingPose(double t)
        {
            var p = new Pose();
            Breathe(p, t); Blink(p, t); p.eyeDY = -2;
            double u = Fmod(t, 1.6), lift = 0;
            if (u < 0.14) lift = P2Out(u / 0.14);
            else if (u < 0.55) lift = 1;
            else if (u < 0.68) lift = Lerp(1, -0.45, P3In(Seg(u, 0.55, 0.68)));
            else if (u < 0.84) lift = Lerp(-0.45, 0.15, P2Out(Seg(u, 0.68, 0.84)));
            else if (u < 0.96) lift = Lerp(0.15, 0, P2InOut(Seg(u, 0.84, 0.96)));
            p.lArm.dx = -11; p.rArm.dx = 11;
            p.lArm.dy += 9 - (float)(8 * lift); p.rArm.dy += 9 - (float)(8 * lift);
            p.bodyDY -= (float)(3 * Math.Max(0, lift)); p.eyeDY -= (float)Math.Max(0, lift);
            return p;
        }

        const double celebrate = 3.0, stompFrame = 0.125, flagFrame = 0.08;
        enum Flag { Limp, Half, Edge, Right, Left, LeftHigh }
        struct FlagKey { public Flag shape; public float sway, hand, lhand; public FlagKey(Flag s, float a, float b, float c) { shape = s; sway = a; hand = b; lhand = c; } }
        static readonly FlagKey[] flagRise = { new FlagKey(Flag.Limp, 0, 0, 0), new FlagKey(Flag.Half, 0, 0, 0), new FlagKey(Flag.Edge, -2, -1, 0) };
        static readonly FlagKey[] flagLoop = {
            new FlagKey(Flag.Right, -5, -3, 4), new FlagKey(Flag.Right, -5, -4, 4), new FlagKey(Flag.Edge, 0, 0, 0),
            new FlagKey(Flag.Edge, 0, 0, 0), new FlagKey(Flag.Left, 4, 3, 0), new FlagKey(Flag.Left, 4, 4, 0),
            new FlagKey(Flag.LeftHigh, 4, 5, 0), new FlagKey(Flag.LeftHigh, 0, 5, 0), new FlagKey(Flag.Edge, 0, 0, 0) };
        static FlagKey KeyAt(double tf)
        {
            int step = (int)(tf / flagFrame);
            return step < flagRise.Length ? flagRise[step] : flagLoop[(step - flagRise.Length) % flagLoop.Length];
        }
        static Pose FlagPose(double tf)
        {
            var p = new Pose(); var k = KeyAt(tf);
            p.eyes = EyeStyle.Happy; p.rArmHidden = true; p.bodyDX = k.sway; p.legUpperDX = k.sway;
            p.lArm.dx = -11; p.lArm.dy = 10 + k.lhand;
            return p;
        }
        static List<int[]> FlagCells(Flag shape)
        {
            var cells = new List<int[]>();
            Action<int, int, int, bool> column = (c, top, bottom, ragged) =>
            {
                for (int r = top; r <= bottom; r++) if (!(ragged && (r - top) % 2 == 1)) cells.Add(new[] { c, r });
            };
            switch (shape)
            {
                case Flag.Limp: column(1, 0, 4, false); column(2, 1, 5, true); break;
                case Flag.Half: for (int c = 1; c <= 5; c++) column(c, c / 2, c / 2 + 3, c == 5); break;
                case Flag.Edge: column(-1, 0, 3, false); for (int c = 1; c <= 4; c++) column(c, c / 3, 5 - c / 2, c == 4); break;
                case Flag.Right: for (int c = 1; c <= 7; c++) { int top = Math.Max(0, (c - 2) / 2); column(c, top, top + 3, c == 7); } break;
                case Flag.Left: for (int c = 1; c <= 6; c++) column(-c, c <= 4 ? 0 : c - 4, c <= 3 ? 3 : c, c == 6); break;
                case Flag.LeftHigh: for (int c = 1; c <= 7; c++) column(-c, c >= 4 ? -1 : 0, c <= 3 ? 4 : 3, c == 7); break;
            }
            return cells;
        }

        static float ViewTop(Scene sc)
        {
            if (sc.mood != Mood.Done) return G.viewTop;
            if (sc.t <= celebrate) return -80;
            return (float)Lerp(-80, -38, P2InOut(Seg(sc.t - celebrate, 0, 0.35)));
        }

        // ---------- desenho ----------

        /// Desenha a cena dentro de `bounds` (coordenadas com y para baixo, como no GDI+).
        public static void Draw(Graphics g, RectangleF bounds, Scene sc)
        {
            float s0 = bounds.Height / G.viewUnits;
            float top = ViewTop(sc);
            float s = bounds.Height / (G.ground + 3 - top);
            float keep = (G.body.X + G.body.Width / 2) * (s0 - s);
            float x0 = bounds.X + 2 + 10 * s0 + keep;
            var st = g.Save();
            g.SetClip(bounds, CombineMode.Intersect);
            g.TranslateTransform(x0, bounds.Y - top * s);
            g.ScaleTransform(s, s);
            Stage(g, sc);
            g.Restore(st);
        }

        static void Fill(Graphics g, Color c, float x, float y, float w, float h)
        {
            using (var b = new SolidBrush(c)) g.FillRectangle(b, x, y, w, h);
        }
        static void Fill(Graphics g, Color c, RectangleF r) { Fill(g, c, r.X, r.Y, r.Width, r.Height); }

        static void Stage(Graphics g, Scene sc)
        {
            double t = sc.t;
            switch (sc.mood)
            {
                case Mood.Idle: { var p = IdlePose(t); p.gx = 0; DrawMascot(g, p, null, null); break; }
                case Mood.Waiting: DrawMascot(g, WaitingPose(t), null, null); DrawQuestion(g, t); break;
                case Mood.Working: DrawMascot(g, WorkingPose(t), DrawHammer, null); DrawSparks(g, t); break;
                case Mood.Done:
                    DrawConfetti(g, t);
                    if (t < celebrate) DrawStomp(g, (int)(t / stompFrame) % 8);
                    else { double tf = t - celebrate; DrawMascot(g, FlagPose(tf), null, gg => DrawFlag(gg, tf)); }
                    break;
            }
        }

        static void ApplyArm(Graphics g, ArmPose a, PointF pv)
        {
            g.TranslateTransform(a.dx, a.dy); g.TranslateTransform(pv.X, pv.Y);
            g.RotateTransform(a.rot); g.TranslateTransform(-pv.X, -pv.Y);
        }

        static void DrawMascot(Graphics g, Pose p, Action<Graphics> prop, Action<Graphics> bodyProp)
        {
            var outer = g.Save();
            g.TranslateTransform(p.gx, p.gy);

            var legs = g.Save();
            g.SetClip(new RectangleF(-60, -80, 300, 80 + G.ground), CombineMode.Intersect);
            for (int i = 0; i < 4; i++)
            {
                var ls = g.Save();
                if (p.legHipPivot)
                {
                    g.TranslateTransform(G.legX[i] + G.legW / 2, G.hip + p.bodyDY);
                    g.RotateTransform(p.legRot[i]);
                    float len = G.ground - G.hip - p.legLift[i];
                    Fill(g, C.clay, -G.legW / 2, -6, G.legW, len + 6);
                }
                else
                {
                    g.TranslateTransform(G.legX[i] + G.legW / 2, G.ground);
                    g.RotateTransform(p.legRot[i]);
                    g.ScaleTransform(1, p.legSY[i]);
                    float full = G.ground - G.hip + 6;
                    if (p.legUpperDX != 0)
                    {
                        Fill(g, C.clay, -G.legW / 2, -9, G.legW, 9);
                        Fill(g, C.clay, -G.legW / 2 + p.legUpperDX, -full, G.legW, full - 9 + 0.5f);
                    }
                    else Fill(g, C.clay, -G.legW / 2, -full, G.legW, full - p.legLift[i]);
                }
                g.Restore(ls);
            }
            g.Restore(legs);

            var body = g.Save();
            g.TranslateTransform(p.bodyDX, p.bodyDY);
            g.TranslateTransform(G.bodyPivot.X, G.bodyPivot.Y);
            g.RotateTransform(p.bodyRot);
            g.ScaleTransform(1, p.bodySY);
            g.TranslateTransform(-G.bodyPivot.X, -G.bodyPivot.Y);

            var a1 = g.Save(); ApplyArm(g, p.lArm, G.lPivot); Fill(g, C.clay, G.lArm); g.Restore(a1);
            if (!p.rArmHidden)
            {
                var r = G.rArm; r.Width += p.rArmReach;
                var a2 = g.Save(); ApplyArm(g, p.rArm, G.rPivot); Fill(g, C.clay, r); g.Restore(a2);
            }
            Fill(g, C.clay, G.body);
            DrawEyes(g, p);
            if (bodyProp != null) bodyProp(g);
            if (prop != null) { var a3 = g.Save(); ApplyArm(g, p.rArm, G.rPivot); prop(g); g.Restore(a3); }
            g.Restore(body);
            g.Restore(outer);
        }

        static void DrawEyes(Graphics g, Pose p)
        {
            float mid = G.body.X + G.body.Width / 2;
            foreach (float ex in G.eyeX)
            {
                float x = ex + p.eyeDX, y = G.eyeY + p.eyeDY;
                if (p.eyes == EyeStyle.Normal)
                {
                    float h = G.eyeSize * p.blink;
                    Fill(g, C.eye, x, y + (G.eyeSize - h) / 2, G.eyeSize, h);
                }
                else
                {
                    float cx = (ex < mid ? mid - 24 : mid + 24) + p.eyeDX, hy = G.body.Y + 8.5f + p.eyeDY;
                    Fill(g, C.eye, cx - 6, hy, 12, 6); Fill(g, C.eye, cx - 12, hy + 6, 6, 6); Fill(g, C.eye, cx + 6, hy + 6, 6, 6);
                }
            }
        }

        static void DrawHammer(Graphics g)
        {
            Fill(g, C.wood, 110, 4, 5, 30);
            Fill(g, C.steel, 101, -4, 23, 11);
            Fill(g, C.steelDark, 119, -4, 5, 11);
            Fill(g, C.clay, G.rArm.X, G.rArm.Y, G.rArm.Width + 11, G.rArm.Height);
        }

        static void DrawFlag(Graphics g, double tf)
        {
            var k = KeyAt(tf);
            const float cell = 6.5f;
            float handTop = G.rArm.Y, hx = G.rArm.X + k.hand;
            Fill(g, C.clay, hx, handTop, G.rArm.Width, G.rArm.Height);
            float poleX = hx + 15, shift = k.shape == Flag.LeftHigh ? cell : 0, poleTop = handTop - 7 * cell;
            foreach (var c in FlagCells(k.shape))
                Fill(g, (c[0] + c[1]) % 2 == 0 ? C.paper : C.flagDark, poleX + shift + c[0] * cell, poleTop + c[1] * cell, cell, cell);
            for (float y = poleTop; y < handTop; y += cell)
                Fill(g, C.white, y >= handTop - 3 * cell ? poleX : poleX + shift, y, cell, cell + 0.3f);
        }

        static void DrawSparks(Graphics g, double t)
        {
            if (t < hammerImpact) return;
            int k = (int)((t - hammerImpact) / hammerPeriod);
            double age = t - (hammerImpact + k * hammerPeriod);
            if (age >= 0.26) return;
            var rng = new LCG(k);
            for (int i = 0; i < 6; i++)
            {
                double ang = -Math.PI * (0.15 + 0.7 * rng.Next()), v = 90 + 80 * rng.Next();
                double x = 133 + Math.Cos(ang) * v * age, y = 52 + Math.Sin(ang) * v * age + 260 * age * age;
                float sz = age < 0.15 ? 4 : 3;
                Fill(g, i % 2 == 0 ? C.gold : C.paper, (float)(Math.Round(x / 2) * 2), (float)(Math.Round(y / 2) * 2), sz, sz);
            }
        }

        static void DrawStomp(Graphics g, int frame)
        {
            float P = G.legW;
            bool mirrored = frame >= 5;
            int f = frame >= 4 ? frame - 4 : frame;
            var rects = new List<RectangleF>();
            Func<float, float> px = x => mirrored ? 8 - x : x;
            Action<float, float, float, float> cell = (x0, y0, x1, y1) =>
            {
                float a = px(x0), b = px(x1);
                rects.Add(new RectangleF(G.body.X + Math.Min(a, b) * P, G.ground - y1 * P, Math.Abs(b - a) * P, (y1 - y0) * P));
            };
            var eyes = new List<float[]>();
            if (f == 0)
            {
                foreach (float lx in new float[] { 0, 2, 5, 7 }) cell(lx, 0, lx + 1, 1.5f);
                cell(0, 1, 8, 6.75f); cell(-2, 1.75f, 0, 3.75f); cell(8, 1.75f, 10, 3.75f);
                eyes.Add(new[] { 0.9f, 3.75f }); eyes.Add(new[] { 5.9f, 3.75f });
            }
            else
            {
                bool high = f == 2;
                float lift = (f == 3 || f == 2) ? 0.3f : 0, drop = high ? -0.25f : 0;
                cell(0, 0, 1, 2.6f); cell(2, 0, 3, 2.6f); cell(5, lift, 6, 3.1f); cell(7, lift, 8, 3.1f);
                cell(0, 2.33f + drop, 2, 8.5f + drop); cell(2, 2.33f + drop, 4, 9.0f + drop); cell(4, 2.8f + drop, 8, 9.5f + drop);
                if (high) { cell(7.5f, 8.2f, 8, 9.6f); cell(7.9f, 8.25f, 9.5f, 10.45f); cell(8, 7.9f, 9.0f, 8.3f); cell(8, 7.6f, 8.5f, 7.95f); }
                else cell(7.75f, 7.5f, 9.75f, 10.4f);
                if (high) cell(-2, 2.9f, 0, 4.9f); else cell(-2, 4.25f, 0, 6.3f);
                eyes.Add(new[] { 0.9f, 6.45f + drop }); eyes.Add(new[] { 6.0f, 7.5f + drop });
            }
            using (var b = new SolidBrush(C.clay)) g.FillRectangles(b, rects.ToArray());
            rects.Clear();
            foreach (var e in eyes) cell(e[0], e[1], e[0] + 1, e[1] + 1);
            using (var b = new SolidBrush(C.eye)) g.FillRectangles(b, rects.ToArray());
        }

        static readonly float[] burstY = { -65, -72, -76, -70, -58, -42, -22, 0 };
        static readonly int[][] burst = {
            new[] { 43,39,0, 55,39,0, 103,44,1, 91,56,1, 18,72,2, 18,84,2, 56,72,1, 56,84,1, 103,86,0, 91,98,0, 30,109,2, 42,121,2, 113,119,2, 101,131,2 },
            new[] { 67,20,0, 79,20,0, 135,20,1, 147,20,1, 67,46,1, 79,58,1, 19,51,2, 31,63,2, 114,85,0, 126,85,0, 54,109,2, 66,109,2, 149,121,2, 161,133,2 },
            new[] { 81,21,0, 69,33,0, 149,32,1, 161,44,1, 69,65,1, 81,65,1, 12,78,2, 24,78,2, 116,86,0, 128,98,0, 55,109,2, 43,121,2, 163,127,2, 163,139,2 },
            new[] { 73,26,0, 73,38,0, 204,34,1, 204,46,1, 67,66,1, 55,78,1, 17,92,2, 140,92,0, 152,92,0, 37,119,2, 37,131,2, 198,136,2, 186,148,2 },
            new[] { 70,56,0, 82,68,0, 204,88,1, 70,109,1, 17,120,2, 157,127,0, 32,154,2, 198,172,2, 186,184,2 },
            new[] { 59,99,0, 189,127,1, 17,193,2, 177,222,2 },
            new[] { 17,149,0, 147,176,1 },
            new[] { 17,203,1 },
        };

        static void DrawConfetti(Graphics g, double t)
        {
            double cycle = 8 * stompFrame;
            const float k = 0.42f;
            float cellW = 235 * k, sq = 12 * k, mid = G.body.X + G.body.Width / 2;
            for (int pass = 0; pass < 2; pass++)
            {
                double delay = pass == 0 ? stompFrame : 6 * stompFrame;
                bool mirrored = pass == 1;
                if (t < delay) continue;
                double n = Math.Floor((t - delay) / cycle), start = delay + n * cycle;
                if (start >= celebrate) continue;
                int frame = (int)((t - start) / stompFrame);
                if (frame >= 8) continue;
                float cx = mirrored ? mid + 15 - cellW : mid - 15, cy = -40 + burstY[frame] * 0.6f;
                var d = burst[frame];
                for (int i = 0; i < d.Length; i += 3)
                {
                    float lx = mirrored ? cellW - d[i] * k - sq : d[i] * k;
                    Fill(g, C.confetti[d[i + 2]], cx + lx, cy + d[i + 1] * k, sq, sq);
                }
            }
        }

        static readonly string[] question = { ".###.", "#...#", "....#", "..##.", "..#..", ".....", "..#.." };
        static void DrawQuestion(Graphics g, double t)
        {
            double u = Fmod(t, 1.6), hop = 0, tilt = 0;
            if (u < 0.16) hop = Math.Sin(u / 0.16 * Math.PI / 2);
            else if (u < 0.55) { hop = 1; tilt = 12 * Math.Sin((u - 0.16) / 0.39 * 2 * Math.PI); }
            else if (u < 0.7) hop = 1 - P3In(Seg(u, 0.55, 0.7)) * 1.25;
            else if (u < 0.86) hop = Lerp(-0.25, 0, P2Out(Seg(u, 0.7, 0.86)));
            const float px = 4; float w = px * 5, h = px * 7;
            var st = g.Save();
            g.TranslateTransform(114 + w / 2, -12 - (float)hop * 5 + h);
            g.RotateTransform((float)tilt);
            g.TranslateTransform(-w / 2, -h);
            var rects = new List<RectangleF>();
            for (int r = 0; r < question.Length; r++)
                for (int c = 0; c < question[r].Length; c++)
                    if (question[r][c] == '#') rects.Add(new RectangleF(c * px, r * px, px, px));
            using (var b = new SolidBrush(C.clay)) g.FillRectangles(b, rects.ToArray());
            g.Restore(st);
        }
    }
}
