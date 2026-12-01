#!/bin/sh
# Claude TOPBAR — instalador.
#   ./install.sh              compila, instala os hooks do Claude Code e abre o app
#   ./install.sh --login      idem, e abre sozinho sempre que você entrar no Mac
#   ./install.sh --uninstall  remove tudo e devolve seu statusline original
set -e
cd "$(dirname "$0")"
DIR="$HOME/.claude/topbar"
SETTINGS="$HOME/.claude/settings.json"
LABEL="com.ofabiodomiciano.claudetopbar"
AGENT="$HOME/Library/LaunchAgents/$LABEL.plist"
BIN="$(pwd)/build/Claude TOPBAR.app/Contents/MacOS/ClaudeTopBar"

stop_app() { pkill -x ClaudeTopBar 2>/dev/null || true; }

if [ "$1" = "--uninstall" ]; then
  [ -f "$SETTINGS" ] && python3 - "$SETTINGS" "$DIR" <<'PY'
import json, os, sys
path, d = sys.argv[1], sys.argv[2]
s = json.load(open(path))
hooks = s.get("hooks", {})
for ev in list(hooks):
    hooks[ev] = [g for g in hooks[ev] if not any("topbar-hook" in h.get("command", "") for h in g.get("hooks", []))]
    if not hooks[ev]: del hooks[ev]
if not hooks: s.pop("hooks", None)
if "/.claude/topbar/" in s.get("statusLine", {}).get("command", ""):
    orig = os.path.join(d, "statusline-original.txt")
    if os.path.exists(orig): s["statusLine"]["command"] = open(orig).read()
    else: s.pop("statusLine")
json.dump(s, open(path, "w"), indent=2)
PY
  launchctl unload "$AGENT" 2>/dev/null || true
  rm -f "$AGENT"; stop_app; rm -rf "$DIR"
  echo "Claude TOPBAR removido."
  exit 0
fi

./build.sh
mkdir -p "$DIR"
cp hooks/topbar-hook.sh hooks/topbar-statusline.sh "$DIR/"
chmod +x "$DIR"/*.sh

mkdir -p "$(dirname "$SETTINGS")"
[ -f "$SETTINGS" ] && cp "$SETTINGS" "$SETTINGS.topbar-backup"
python3 - "$SETTINGS" "$DIR" <<'PY'
import json, os, sys
path, d = sys.argv[1], sys.argv[2]
s = json.load(open(path)) if os.path.exists(path) else {}
hooks = s.setdefault("hooks", {})

# Limpa hooks de versões anteriores (touchbar-claude / claudebar) e da própria TOPBAR.
old = ("topbar-hook", "claudebar-hook")
for ev in list(hooks):
    hooks[ev] = [g for g in hooks[ev] if not any(o in h.get("command", "") for h in g.get("hooks", []) for o in old)]
    if not hooks[ev]: del hooks[ev]

hook = lambda st: '"$HOME/.claude/topbar/topbar-hook.sh" ' + st
for ev, matcher, st in [
    ("SessionStart", None, "idle"),
    ("UserPromptSubmit", None, "working"),
    ("PreToolUse", "*", "working"),
    ("PostToolUse", "*", "working"),
    ("Notification", "permission_prompt", "waiting"),
    ("Stop", None, "done"),
    ("SessionEnd", None, "end"),
]:
    g = {"hooks": [{"type": "command", "command": hook(st), "timeout": 5}]}
    if matcher: g = {"matcher": matcher, **g}
    hooks.setdefault(ev, []).append(g)

# Statusline: se você já tem um, ele continua aparecendo — a TOPBAR só "escuta" os dados.
cur = s.get("statusLine", {}).get("command", "")
orig = None
if "claudebar" in cur:   # instalação antiga do touchbar-claude / menubar-claude
    o = os.path.expanduser("~/.claude/claudebar/statusline-original.txt")
    orig = open(o).read() if os.path.exists(o) else None
elif cur and "/.claude/topbar/" not in cur:
    orig = cur
elif "/.claude/topbar/" in cur:
    o = os.path.join(d, "statusline-original.txt")
    orig = open(o).read() if os.path.exists(o) else None

wrapper = os.path.join(d, "statusline.sh")
with open(wrapper, "w") as f:
    f.write('#!/bin/sh\njson=$(cat)\nprintf "%s" "$json" | "$HOME/.claude/topbar/topbar-statusline.sh"\n')
    if orig: f.write('printf "%s" "$json" | ' + orig + '\n')
os.chmod(wrapper, 0o755)
if orig: open(os.path.join(d, "statusline-original.txt"), "w").write(orig)
s["statusLine"] = {"type": "command", "command": '"$HOME/.claude/topbar/statusline.sh"'}
json.dump(s, open(path, "w"), indent=2)
print("Hooks instalados em", path + (" (seu statusline foi mantido)" if orig else ""))
PY

# Versões antigas rodando? Fecha.
pkill -x TouchbarClaude 2>/dev/null || true
pkill -x MenubarClaude 2>/dev/null || true

if [ "$1" = "--login" ]; then
  mkdir -p "$HOME/Library/LaunchAgents"
  cat > "$AGENT" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key><array><string>$BIN</string></array>
  <key>RunAtLoad</key><true/>
</dict></plist>
PLIST
  launchctl unload "$AGENT" 2>/dev/null || true
  launchctl load "$AGENT"
  echo "O Claude TOPBAR vai abrir sozinho quando você entrar no Mac."
fi

stop_app
sleep 0.5
# Apps sem notarização da Apple são barrados pelo "open" nos macOS mais novos;
# rodar o executável direto funciona.
nohup "$BIN" >/dev/null 2>&1 &
echo "Claude TOPBAR rodando — olhe a barra de menus."
