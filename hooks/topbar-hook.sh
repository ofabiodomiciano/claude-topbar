#!/bin/sh
# Claude TOPBAR — hook do Claude Code.
# Uso: topbar-hook.sh idle|working|waiting|done|end   (o JSON do evento chega pela entrada)
# Grava ~/.claude/topbar/sessions/<id> como "estado since workStart updated ferramenta"
# e ~/.claude/topbar/meta/<id> com transcript, pasta, app, processos, projeto e branch.
# Não pode imprimir nada: a saída do UserPromptSubmit entraria no prompt.

state="$1"
root="$HOME/.claude/topbar"
mkdir -p "$root/sessions" "$root/meta" 2>/dev/null

json=$(cat)
get() {
  v=$(printf '%s' "$json" | plutil -extract "$1" raw -o - - 2>/dev/null) || v=""
  case "$v" in *"Could not extract"*) v="" ;; esac
  printf '%s' "$v"
}

sid=$(get session_id | tr -cd 'A-Za-z0-9_-'); [ -n "$sid" ] || sid=default
tool=$(get tool_name | tr -cd 'A-Za-z0-9_.-')
file="$root/sessions/$sid"
meta="$root/meta/$sid"

if [ "$state" = "end" ]; then
  rm -f "$file" "$meta"
  exit 0
fi

# Metadados: o app que hospeda a sessão (para o clique trazê-lo à frente), projeto e branch.
transcript=$(get transcript_path)
cwd=$(get cwd)
if [ -n "$transcript" ]; then
  app=""; pids=""
  [ -f "$meta" ] && { app=$(sed -n 3p "$meta"); pids=$(sed -n 4p "$meta"); }
  if [ -z "$pids" ]; then
    app=$(printf '%s' "${__CFBundleIdentifier:-}" | tr -cd 'A-Za-z0-9._-')
    p=$PPID; n=0
    while [ -n "$p" ] && [ "$p" -gt 1 ] 2>/dev/null && [ $n -lt 15 ]; do
      pids="$pids $p"; p=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' '); n=$((n + 1))
    done
    pids=${pids# }
  fi
  project=${cwd##*/}; branch=""
  if [ -n "$cwd" ]; then
    info=$(unset GIT_DIR GIT_WORK_TREE; git -C "$cwd" rev-parse --show-toplevel --git-common-dir --symbolic-full-name HEAD 2>/dev/null)
    top=$(printf '%s\n' "$info" | sed -n 1p)
    common=$(printf '%s\n' "$info" | sed -n 2p)
    ref=$(printf '%s\n' "$info" | sed -n 3p)
    case "$top" in /*) project=${top##*/} ;; esac
    case "$common" in /*/.git) common=${common%/.git}; project=${common##*/} ;; esac   # worktree → repo principal
    case "$ref" in refs/heads/*) branch=${ref#refs/heads/} ;; esac
  fi
  printf '%s\n%s\n%s\n%s\n%s\n%s\n' "$transcript" "$cwd" "$app" "$pids" "$project" "$branch" > "$meta"
fi

now=$(date +%s)
prev=""; psince=$now; pwork=$now
[ -f "$file" ] && read -r prev psince pwork _ < "$file"

since=$now; work=$now
case "$prev" in working|waiting) [ "$state" != "idle" ] && work=$pwork ;; esac
[ "$prev" = "$state" ] && since=$psince

printf '%s %s %s %s %s\n' "$state" "$since" "$work" "$now" "$tool" > "$file.tmp" && mv -f "$file.tmp" "$file"
exit 0
