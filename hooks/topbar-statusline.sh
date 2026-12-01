#!/bin/sh
# Claude TOPBAR — guarda o que o Claude Code passa para o statusline (limite de contexto e
# uso do plano) para o menu mostrar. Não imprime nada.
dir="$HOME/.claude/topbar/status"
mkdir -p "$dir" 2>/dev/null
json=$(cat)
sid=$(printf '%s' "$json" | plutil -extract session_id raw -o - - 2>/dev/null) || sid=""
case "$sid" in *"Could not extract"*|"") sid=default ;; esac
sid=$(printf '%s' "$sid" | tr -cd 'A-Za-z0-9_-')
printf '%s' "$json" > "$dir/$sid.tmp" && mv -f "$dir/$sid.tmp" "$dir/$sid.json"
exit 0
