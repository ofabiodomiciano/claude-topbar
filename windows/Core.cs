// Claude TOPBAR para Windows — sessões, transcript, uso do plano, textos e preferências.

using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using System.Web.Script.Serialization;

namespace ClaudeTopBar
{
    static class Paths
    {
        public static readonly string Home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        public static readonly string Root = Path.Combine(Home, ".claude", "topbar");
        public static readonly string Sessions = Path.Combine(Root, "sessions");
        public static readonly string Meta = Path.Combine(Root, "meta");
        public static readonly string Status = Path.Combine(Root, "status");
        public static readonly string Prefs = Path.Combine(Root, "preferencias.ini");
        public static readonly string Settings = Path.Combine(Home, ".claude", "settings.json");
    }

    static class Clock
    {
        static readonly Stopwatch sw = Stopwatch.StartNew();
        public static double Mono { get { return sw.Elapsed.TotalSeconds; } }
        public static double Unix { get { return (DateTime.UtcNow - new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc)).TotalSeconds; } }
    }

    public class Session
    {
        public string Id, State, Tool;
        public double Since, WorkStart, Updated;

        public static Session Parse(string id, string line)
        {
            var p = line.Trim().Split(new[] { ' ' }, 5);
            double a, b, c;
            var inv = CultureInfo.InvariantCulture;
            if (p.Length < 4 || !double.TryParse(p[1], NumberStyles.Float, inv, out a) ||
                !double.TryParse(p[2], NumberStyles.Float, inv, out b) || !double.TryParse(p[3], NumberStyles.Float, inv, out c)) return null;
            return new Session { Id = id, State = p[0], Since = a, WorkStart = b, Updated = c, Tool = p.Length > 4 ? p[4] : "" };
        }

        public string[] MetaLines()
        {
            try { return File.ReadAllText(Path.Combine(Paths.Meta, Id), Encoding.UTF8).Replace("\r", "").Split('\n'); }
            catch { return new string[0]; }
        }
        static string At(string[] l, int i) { return i < l.Length ? l[i] : ""; }
        public string Transcript { get { return At(MetaLines(), 0); } }
        public string Project
        {
            get
            {
                var l = MetaLines();
                string p = At(l, 4);
                if (p == "") p = Path.GetFileName(At(l, 1).TrimEnd('\\', '/'));
                return p == "" ? "Sessão " + Id.Substring(0, Math.Min(6, Id.Length)) : p;
            }
        }
        public string Branch { get { return At(MetaLines(), 5); } }
        public int[] Pids
        {
            get
            {
                var r = new List<int>(); int n;
                foreach (var s in At(MetaLines(), 3).Split(' ')) if (int.TryParse(s, out n)) r.Add(n);
                return r.ToArray();
            }
        }
    }

    public class SessionInfo
    {
        public string Model = "", Effort = "", Project = "", Branch = "";
        public int Context;
        public DateTime? LastReply;
        public bool Empty { get { return Model == "" && Context == 0; } }

        public static string Strip(string id)
        {
            return System.Text.RegularExpressions.Regex.Replace(id.Replace("[1m]", ""), "[-@][0-9]{8}$", "");
        }
        public string ModelName
        {
            get
            {
                if (!Model.StartsWith("claude-")) return Model;
                var parts = Strip(Model).Substring(7).Split('-');
                Func<string, bool> num = s => s.Length > 0 && s.All(ch => char.IsDigit(ch) || ch == '.');
                var fam = parts.FirstOrDefault(x => !num(x));
                if (fam == null) return Model;
                var ver = string.Join(".", parts.Where(x => num(x) && x.Length <= 3));
                return char.ToUpper(fam[0]) + fam.Substring(1) + (ver == "" ? "" : " " + ver);
            }
        }
    }

    /// Lê o transcript (.jsonl) só a partir dos bytes novos.
    class TranscriptReader
    {
        class St { public long Offset; public SessionInfo Info = new SessionInfo(); public byte[] Partial = new byte[0]; }
        readonly Dictionary<string, St> states = new Dictionary<string, St>();
        readonly JavaScriptSerializer json = new JavaScriptSerializer { MaxJsonLength = int.MaxValue };

        public SessionInfo Read(string path)
        {
            if (string.IsNullOrEmpty(path) || !File.Exists(path)) return null;
            St st; if (!states.TryGetValue(path, out st)) st = new St();
            try
            {
                using (var fs = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
                {
                    if (fs.Length < st.Offset) st = new St();
                    if (fs.Length > st.Offset)
                    {
                        fs.Seek(st.Offset, SeekOrigin.Begin);
                        var chunk = new byte[fs.Length - st.Offset];
                        int got = fs.Read(chunk, 0, chunk.Length);
                        st.Offset += got;
                        var all = new byte[st.Partial.Length + got];
                        Buffer.BlockCopy(st.Partial, 0, all, 0, st.Partial.Length);
                        Buffer.BlockCopy(chunk, 0, all, st.Partial.Length, got);
                        int start = 0;
                        for (int i = 0; i < all.Length; i++)
                        {
                            if (all[i] != (byte)'\n') continue;
                            if (i > start) Consume(Encoding.UTF8.GetString(all, start, i - start), st.Info);
                            start = i + 1;
                        }
                        st.Partial = new byte[all.Length - start];
                        Buffer.BlockCopy(all, start, st.Partial, 0, st.Partial.Length);
                    }
                }
            }
            catch { }
            states[path] = st;
            return st.Info;
        }

        void Consume(string line, SessionInfo info)
        {
            Dictionary<string, object> o;
            try { o = json.DeserializeObject(line) as Dictionary<string, object>; } catch { return; }
            if (o == null) return;
            object v;
            if (o.TryGetValue("isSidechain", out v) && v is bool && (bool)v) return;
            if (o.TryGetValue("subtype", out v) && (v as string) == "compact_boundary") info.Context = 0;
            if (!o.TryGetValue("type", out v) || (v as string) != "assistant") return;
            if (!o.TryGetValue("message", out v)) return;
            var msg = v as Dictionary<string, object>;
            if (msg == null || !msg.TryGetValue("model", out v)) return;
            var model = v as string;
            if (model == null || model == "<synthetic>") return;
            int tokens = 0;
            if (msg.TryGetValue("usage", out v) && v is Dictionary<string, object>)
            {
                var u = (Dictionary<string, object>)v;
                foreach (var k in new[] { "input_tokens", "cache_read_input_tokens", "cache_creation_input_tokens" })
                    if (u.TryGetValue(k, out v) && v != null) tokens += Convert.ToInt32(v);
            }
            info.Model = model;
            info.Effort = o.TryGetValue("effort", out v) ? (v as string ?? "") : "";
            DateTime d;
            if (o.TryGetValue("timestamp", out v) && DateTime.TryParse(v as string, CultureInfo.InvariantCulture, DateTimeStyles.AdjustToUniversal | DateTimeStyles.AssumeUniversal, out d)) info.LastReply = d;
            if (tokens > 0) info.Context = tokens;
        }
    }

    /// Limite de contexto e uso do plano (salvos pelo statusline).
    public class Usage
    {
        public int? ContextLimit;
        public double[] FiveHour, Week;   // { usado %, reset (unix) }

        public static Usage Load(string sid, SessionInfo info)
        {
            var path = Path.Combine(Paths.Status, sid + ".json");
            if (info.LastReply == null || !File.Exists(path)) return null;
            var saved = File.GetLastWriteTimeUtc(path);
            var reply = info.LastReply.Value;
            if (saved <= reply.AddSeconds(-10)) return null;
            Dictionary<string, object> o;
            try { o = new JavaScriptSerializer().DeserializeObject(File.ReadAllText(path)) as Dictionary<string, object>; } catch { return null; }
            if (o == null) return null;
            var u = new Usage();
            object v;
            if (o.TryGetValue("context_window", out v) && v is Dictionary<string, object>)
            {
                var w = (Dictionary<string, object>)v;
                object cu, size, model;
                if (w.TryGetValue("current_usage", out cu) && cu != null && w.TryGetValue("context_window_size", out size) && size != null &&
                    o.TryGetValue("model", out model) && model is Dictionary<string, object>)
                {
                    object id; ((Dictionary<string, object>)model).TryGetValue("id", out id);
                    if (id is string && SessionInfo.Strip((string)id) == SessionInfo.Strip(info.Model) && Convert.ToInt32(size) > 0)
                        u.ContextLimit = Convert.ToInt32(size);
                }
            }
            if (saved >= reply && (DateTime.UtcNow - reply).TotalSeconds <= 300 && o.TryGetValue("rate_limits", out v) && v is Dictionary<string, object>)
            {
                var rl = (Dictionary<string, object>)v;
                u.FiveHour = Window(rl, "five_hour");
                u.Week = Window(rl, "seven_day");
            }
            return u;
        }
        static double[] Window(Dictionary<string, object> rl, string key)
        {
            object v, used, reset;
            if (!rl.TryGetValue(key, out v) || !(v is Dictionary<string, object>)) return null;
            var w = (Dictionary<string, object>)v;
            if (!w.TryGetValue("used_percentage", out used) || !w.TryGetValue("resets_at", out reset) || used == null || reset == null) return null;
            double r = Convert.ToDouble(reset, CultureInfo.InvariantCulture);
            if (r <= Clock.Unix) return null;
            return new[] { Convert.ToDouble(used, CultureInfo.InvariantCulture), r };
        }
    }

    public class SessionStore
    {
        const double DoneFor = 60, WorkingExpires = 1200, ForgetAfter = 12 * 3600;
        public List<Session> All = new List<Session>(), Tracked = new List<Session>();
        public Mood Mood = Mood.Idle;
        public double MoodStart = Clock.Mono;
        public event Action<Mood> MoodChanged;
        string pinned;
        double lastRead = -1, previewUntil;
        Mood? preview;
        readonly TranscriptReader reader = new TranscriptReader();

        public string Pinned { get { return pinned; } set { pinned = value; Refresh(true); } }

        public void Refresh(bool force = false)
        {
            double now = Clock.Mono;
            if (!force && now - lastRead < 0.4) return;
            lastRead = now;
            All = Load();
            if (pinned != null && !All.Any(s => s.Id == pinned)) { pinned = null; }
            Tracked = pinned == null ? All : All.Where(s => s.Id == pinned).ToList();
            Mood next = Live();
            if (preview.HasValue) { if (now < previewUntil) next = preview.Value; else preview = null; }
            if (next != Mood)
            {
                Mood = next; MoodStart = now;
                if (MoodChanged != null) MoodChanged(next);
            }
        }

        public void RunPreview(Mood m)
        {
            preview = m; previewUntil = Clock.Mono + (m == Mood.Done ? 20 : 12);
            Mood = m == Mood.Idle ? Mood.Working : Mood.Idle;
            Refresh(true);
        }

        static List<Session> Load()
        {
            var list = new List<Session>();
            if (!Directory.Exists(Paths.Sessions)) return list;
            double now = Clock.Unix;
            foreach (var f in Directory.GetFiles(Paths.Sessions))
            {
                var name = Path.GetFileName(f);
                if (name.StartsWith(".") || name.EndsWith(".tmp")) continue;
                Session s;
                try { s = Session.Parse(name, File.ReadAllText(f)); } catch { continue; }
                if (s == null) continue;
                if (now - s.Updated > ForgetAfter) { try { File.Delete(f); } catch { } continue; }
                list.Add(s);
            }
            return list;
        }

        double Now { get { return Clock.Unix; } }
        public List<Session> Working { get { return Tracked.Where(s => s.State == "working" && Now - s.Updated < WorkingExpires).ToList(); } }
        public List<Session> Waiting { get { return Tracked.Where(s => s.State == "waiting").ToList(); } }
        public List<Session> Done { get { return Tracked.Where(s => s.State == "done" && Now - s.Since < DoneFor).ToList(); } }

        Mood Live()
        {
            if (Waiting.Count > 0) return Mood.Waiting;
            if (Working.Count > 0) return Mood.Working;
            if (Done.Count > 0) return Mood.Done;
            return Mood.Idle;
        }

        public Session Focus
        {
            get
            {
                List<Session> g;
                switch (Mood) { case Mood.Waiting: g = Waiting; break; case Mood.Working: g = Working; break; case Mood.Done: g = Done; break; default: g = Tracked; break; }
                if (g.Count == 0) g = Tracked;
                return g.OrderByDescending(s => s.Updated).FirstOrDefault();
            }
        }

        double cacheAt = -10; string cacheId; SessionInfo cacheInfo; Usage cacheUsage;
        public SessionInfo Details(out Usage usage)
        {
            var f = Focus; string id = f == null ? null : f.Id;
            if (Clock.Mono - cacheAt < 1 && cacheId == id) { usage = cacheUsage; return cacheInfo; }
            SessionInfo info = null; usage = null;
            if (f != null)
            {
                var i = reader.Read(f.Transcript);
                if (i != null)
                {
                    i.Project = f.Project; i.Branch = f.Branch;
                    info = i; usage = Usage.Load(f.Id, i);
                }
            }
            cacheAt = Clock.Mono; cacheId = id; cacheInfo = info; cacheUsage = usage;
            return info;
        }

        // ---------- ir para a sessão ----------
        [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
        [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int cmd);
        [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);

        public void BringToFront()
        {
            IntPtr win = IntPtr.Zero;
            var f = Focus;
            if (f != null)
                foreach (var pid in f.Pids)
                {
                    try { var p = Process.GetProcessById(pid); if (p.MainWindowHandle != IntPtr.Zero) { win = p.MainWindowHandle; break; } } catch { }
                }
            if (win == IntPtr.Zero)
                foreach (var name in new[] { "WindowsTerminal", "Code", "Cursor", "claude", "Claude" })
                {
                    var p = Process.GetProcessesByName(name).FirstOrDefault(x => x.MainWindowHandle != IntPtr.Zero);
                    if (p != null) { win = p.MainWindowHandle; break; }
                }
            if (win == IntPtr.Zero) return;
            if (IsIconic(win)) ShowWindow(win, 9);
            SetForegroundWindow(win);
        }
    }

    static class Fmt
    {
        public static string Tokens(int n)
        {
            if (n >= 1000000) return (n / 1e6).ToString(n % 1000000 == 0 ? "0" : "0.0", CultureInfo.InvariantCulture) + "M";
            if (n >= 1000) return Math.Round(n / 1000.0) + "k";
            return n.ToString();
        }
        public static string Duration(double s)
        {
            int i = (int)Math.Max(0, s);
            if (i < 60) return i + "s";
            if (i < 3600) return (i / 60) + "m " + (i % 60) + "s";
            return (i / 3600) + "h " + (i % 3600 / 60) + "m";
        }
        public static string Until(double epoch)
        {
            int m = (int)(Math.Max(0, epoch - Clock.Unix) / 60);
            if (m >= 1440) return (m / 1440) + "d" + (m % 1440 / 60) + "h";
            return m >= 60 ? (m / 60) + "h" + (m % 60) + "m" : m + "m";
        }
        public static string Meter(double pct)
        {
            int n = Math.Max(0, Math.Min(10, (int)Math.Round(pct / 10)));
            return new string('▰', n) + new string('▱', 10 - n);
        }
    }

    static class Words
    {
        static readonly string[] verbs = {
            "Forjando", "Cozinhando", "Tramando", "Martelando", "Rabiscando", "Montando", "Lapidando",
            "Pensando", "Matutando", "Costurando", "Moldando", "Fermentando", "Destrinchando", "Aprontando",
            "Garimpando", "Remexendo", "Caprichando", "Arquitetando", "Bolando", "Tecendo", "Polindo",
            "Calibrando", "Esculpindo", "Alinhavando", "Decifrando", "Maquinando", "Engenhando" };

        public static string Tool(string name)
        {
            switch (name)
            {
                case "": return "Pensando";
                case "Bash": case "BashOutput": case "KillShell": case "PowerShell": return "Rodando comando";
                case "Edit": case "MultiEdit": case "Write": case "NotebookEdit": return "Editando arquivos";
                case "Read": return "Lendo arquivos";
                case "Grep": case "Glob": case "LS": return "Buscando no código";
                case "WebFetch": case "WebSearch": return "Navegando na web";
                case "Task": case "Agent": return "Rodando subagente";
                case "TodoWrite": return "Planejando";
                default: return name.StartsWith("mcp__") ? "Usando ferramenta" : name;
            }
        }

        public static Scene Scene(SessionStore st)
        {
            double t = Clock.Mono - st.MoodStart, now = Clock.Unix;
            switch (st.Mood)
            {
                case Mood.Waiting:
                    int n = st.Waiting.Count;
                    return new Scene(Mood.Waiting, t, "Precisa de você", n > 1 ? n + " sessões pedindo permissão" : "Claude está pedindo permissão");
                case Mood.Working:
                    var list = st.Working.OrderByDescending(s => s.Updated).ToList();
                    string sub = "Editando arquivos · " + Fmt.Duration(t);
                    if (list.Count > 0)
                    {
                        sub = Tool(list[0].Tool) + " · " + Fmt.Duration(now - list[0].WorkStart);
                        if (list.Count > 1) sub += " · " + list.Count + " sessões";
                    }
                    int seed = list.Count > 0 ? (int)(list[0].WorkStart % verbs.Length) : 0;
                    string verb = verbs[(seed + (int)(t / 3.2) * 7) % verbs.Length];
                    return new Scene(Mood.Working, t, verb + new string('.', (int)(t * 2.5) % 4), sub);
                case Mood.Done:
                    string d = "Tudo pronto";
                    var last = st.Done.OrderByDescending(s => s.Since).FirstOrDefault();
                    if (last != null && last.Since > last.WorkStart && last.WorkStart > 0) d = "Terminou em " + Fmt.Duration(last.Since - last.WorkStart);
                    return new Scene(Mood.Done, t, "Feito!", d);
                default:
                    return new Scene(Mood.Idle, t, "Pronto", "Esperando seu prompt");
            }
        }

        public static string Bar(Scene s)
        {
            string title = s.title.TrimEnd('.');
            switch (s.mood)
            {
                case Mood.Working: return (title + new string('.', s.title.Length - title.Length)).PadRight(title.Length + 3) + " " + s.subtitle;
                case Mood.Done: return title + " " + s.subtitle;
                default: return title;
            }
        }
    }

    /// Preferências num .ini simples em ~/.claude/topbar.
    static class Prefs
    {
        static Dictionary<string, string> data;
        static void Load()
        {
            if (data != null) return;
            data = new Dictionary<string, string>();
            try { foreach (var l in File.ReadAllLines(Paths.Prefs)) { int i = l.IndexOf('='); if (i > 0) data[l.Substring(0, i)] = l.Substring(i + 1); } } catch { }
        }
        public static string Get(string k, string def) { Load(); string v; return data.TryGetValue(k, out v) ? v : def; }
        public static void Set(string k, string v)
        {
            Load(); data[k] = v;
            try { Directory.CreateDirectory(Paths.Root); File.WriteAllLines(Paths.Prefs, data.Select(p => p.Key + "=" + p.Value)); } catch { }
        }
        public static bool Bool(string k, bool def) { return Get(k, def ? "1" : "0") == "1"; }
        public static void SetBool(string k, bool v) { Set(k, v ? "1" : "0"); }
    }

    /// Convite para seguir o autor: pouco depois de instalar e depois a cada 10 dias.
    static class Instagram
    {
        public const string Handle = "ofabiodomiciano";
        const double Every = 10 * 24 * 3600, FirstDelay = 90;

        public static bool Due
        {
            get
            {
                if (Prefs.Bool("instagramJaSegue", false)) return false;
                double next;
                if (!double.TryParse(Prefs.Get("instagramProximo", ""), NumberStyles.Float, CultureInfo.InvariantCulture, out next))
                {
                    Prefs.Set("instagramProximo", (Clock.Unix + FirstDelay).ToString(CultureInfo.InvariantCulture));
                    return false;
                }
                return Clock.Unix >= next;
            }
        }
        public static void Snooze() { Prefs.Set("instagramProximo", (Clock.Unix + Every).ToString(CultureInfo.InvariantCulture)); }
        public static void Open() { try { Process.Start("https://instagram.com/" + Handle); } catch { } Snooze(); }
        public static void AlreadyFollowing() { Prefs.SetBool("instagramJaSegue", true); }
    }
}
