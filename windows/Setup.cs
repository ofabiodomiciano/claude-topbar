// Claude TOPBAR para Windows — instala/remove os hooks no ~/.claude/settings.json.
// Chamado pelo instalar.ps1:  ClaudeTopBar.exe --instalar-hooks   |   --remover-hooks

using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using System.Web.Script.Serialization;

namespace ClaudeTopBar
{
    static class Setup
    {
        static string Ps(string script, string arg)
        {
            string path = Path.Combine(Paths.Root, script).Replace('\\', '/');
            return "powershell -NoProfile -ExecutionPolicy Bypass -File \"" + path + "\"" + (arg == null ? "" : " " + arg);
        }
        static bool Ours(string cmd) { return cmd.Contains("topbar-hook") || cmd.Contains("claudebar-hook"); }

        static Dictionary<string, object> Read()
        {
            if (!File.Exists(Paths.Settings)) return new Dictionary<string, object>();
            var o = new JavaScriptSerializer().DeserializeObject(File.ReadAllText(Paths.Settings, Encoding.UTF8)) as Dictionary<string, object>;
            return o ?? new Dictionary<string, object>();
        }
        static void Write(Dictionary<string, object> s)
        {
            var sb = new StringBuilder(); Json(sb, s, 0); sb.Append('\n');
            File.WriteAllText(Paths.Settings, sb.ToString(), new UTF8Encoding(false));
        }

        static void RemoveOurHooks(Dictionary<string, object> s)
        {
            object h; if (!s.TryGetValue("hooks", out h) || !(h is Dictionary<string, object>)) return;
            var hooks = (Dictionary<string, object>)h;
            foreach (var ev in hooks.Keys.ToList())
            {
                var groups = (hooks[ev] as object[] ?? new object[0]).Where(g =>
                {
                    var gd = g as Dictionary<string, object>; object list;
                    if (gd == null || !gd.TryGetValue("hooks", out list)) return true;
                    return !((list as object[]) ?? new object[0]).OfType<Dictionary<string, object>>()
                        .Any(x => { object c; return x.TryGetValue("command", out c) && Ours(c as string ?? ""); });
                }).ToArray();
                if (groups.Length == 0) hooks.Remove(ev); else hooks[ev] = groups;
            }
            if (hooks.Count == 0) s.Remove("hooks");
        }

        public static int Install(string unused)
        {
            try
            {
                Directory.CreateDirectory(Paths.Root);
                var s = Read();
                if (File.Exists(Paths.Settings)) File.Copy(Paths.Settings, Paths.Settings + ".topbar-backup", true);
                RemoveOurHooks(s);
                object h;
                var hooks = s.TryGetValue("hooks", out h) && h is Dictionary<string, object> ? (Dictionary<string, object>)h : new Dictionary<string, object>();
                s["hooks"] = hooks;
                var wanted = new[] {
                    new[] { "SessionStart", null, "idle" }, new[] { "UserPromptSubmit", null, "working" },
                    new[] { "PreToolUse", "*", "working" }, new[] { "PostToolUse", "*", "working" },
                    new[] { "Notification", "permission_prompt", "waiting" }, new[] { "Stop", null, "done" },
                    new[] { "SessionEnd", null, "end" } };
                foreach (var w in wanted)
                {
                    var g = new Dictionary<string, object>();
                    if (w[1] != null) g["matcher"] = w[1];
                    g["hooks"] = new object[] { new Dictionary<string, object> { { "type", "command" }, { "command", Ps("topbar-hook.ps1", w[2]) }, { "timeout", 10 } } };
                    object cur; var list = s.ContainsKey("hooks") && hooks.TryGetValue(w[0], out cur) ? ((cur as object[]) ?? new object[0]).ToList() : new List<object>();
                    list.Add(g);
                    hooks[w[0]] = list.ToArray();
                }

                // Statusline: o seu continua aparecendo; a TOPBAR só guarda os dados.
                string orig = null; object sl;
                if (s.TryGetValue("statusLine", out sl) && sl is Dictionary<string, object>)
                {
                    object c; ((Dictionary<string, object>)sl).TryGetValue("command", out c);
                    var cmd = c as string ?? "";
                    if (cmd != "" && !cmd.Contains("/.claude/topbar/") && !cmd.Contains("\\.claude\\topbar\\")) orig = cmd;
                }
                var origFile = Path.Combine(Paths.Root, "statusline-original.txt");
                if (orig != null) File.WriteAllText(origFile, orig, new UTF8Encoding(false));
                s["statusLine"] = new Dictionary<string, object> { { "type", "command" }, { "command", Ps("topbar-statusline.ps1", null) } };
                Write(s);
                Console.WriteLine("Hooks instalados em " + Paths.Settings + (File.Exists(origFile) ? " (seu statusline foi mantido)" : ""));
                return 0;
            }
            catch (Exception e) { Console.Error.WriteLine("Erro ao editar settings.json: " + e.Message); return 1; }
        }

        public static int Uninstall()
        {
            try
            {
                if (!File.Exists(Paths.Settings)) return 0;
                var s = Read();
                RemoveOurHooks(s);
                object sl;
                if (s.TryGetValue("statusLine", out sl) && sl is Dictionary<string, object>)
                {
                    object c; ((Dictionary<string, object>)sl).TryGetValue("command", out c);
                    if ((c as string ?? "").Contains("topbar-statusline"))
                    {
                        var origFile = Path.Combine(Paths.Root, "statusline-original.txt");
                        if (File.Exists(origFile)) ((Dictionary<string, object>)sl)["command"] = File.ReadAllText(origFile).Trim();
                        else s.Remove("statusLine");
                    }
                }
                Write(s);
                return 0;
            }
            catch (Exception e) { Console.Error.WriteLine("Erro ao editar settings.json: " + e.Message); return 1; }
        }

        // JSON com indentação de 2 espaços (o JavaScriptSerializer só escreve numa linha).
        static void Json(StringBuilder sb, object v, int ind)
        {
            string pad = new string(' ', ind * 2), pad2 = new string(' ', (ind + 1) * 2);
            if (v == null) sb.Append("null");
            else if (v is string) Str(sb, (string)v);
            else if (v is bool) sb.Append((bool)v ? "true" : "false");
            else if (v is IDictionary)
            {
                var d = (IDictionary)v;
                if (d.Count == 0) { sb.Append("{}"); return; }
                sb.Append("{\n"); int i = 0;
                foreach (DictionaryEntry e in d)
                {
                    sb.Append(pad2); Str(sb, e.Key.ToString()); sb.Append(": "); Json(sb, e.Value, ind + 1);
                    sb.Append(++i < d.Count ? ",\n" : "\n");
                }
                sb.Append(pad).Append('}');
            }
            else if (v is IEnumerable)
            {
                var items = ((IEnumerable)v).Cast<object>().ToList();
                if (items.Count == 0) { sb.Append("[]"); return; }
                sb.Append("[\n");
                for (int i = 0; i < items.Count; i++) { sb.Append(pad2); Json(sb, items[i], ind + 1); sb.Append(i < items.Count - 1 ? ",\n" : "\n"); }
                sb.Append(pad).Append(']');
            }
            else if (v is IFormattable) sb.Append(((IFormattable)v).ToString(null, CultureInfo.InvariantCulture));
            else Str(sb, v.ToString());
        }
        static void Str(StringBuilder sb, string s)
        {
            sb.Append('"');
            foreach (char c in s)
            {
                switch (c)
                {
                    case '"': sb.Append("\\\""); break;
                    case '\\': sb.Append("\\\\"); break;
                    case '\n': sb.Append("\\n"); break;
                    case '\r': sb.Append("\\r"); break;
                    case '\t': sb.Append("\\t"); break;
                    default: if (c < 0x20) sb.Append("\\u" + ((int)c).ToString("x4")); else sb.Append(c); break;
                }
            }
            sb.Append('"');
        }
    }
}
