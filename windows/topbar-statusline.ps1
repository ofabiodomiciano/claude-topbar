# Claude TOPBAR (Windows) — guarda o que o Claude Code passa para o statusline (limite de
# contexto e uso do plano). Se você já tinha um statusline, ele continua rodando e aparecendo.
$ErrorActionPreference = "SilentlyContinue"
$utf8 = New-Object System.Text.UTF8Encoding $false
[Console]::InputEncoding = $utf8
[Console]::OutputEncoding = $utf8
$OutputEncoding = $utf8

$root = Join-Path $env:USERPROFILE ".claude\topbar"
$dir = Join-Path $root "status"
New-Item -ItemType Directory -Force -Path $dir | Out-Null
$raw = [Console]::In.ReadToEnd()
$sid = "default"
try { $j = $raw | ConvertFrom-Json; if ($j.session_id) { $sid = $j.session_id -replace '[^A-Za-z0-9_-]', '' } } catch {}
[IO.File]::WriteAllText((Join-Path $dir "$sid.json.tmp"), $raw, $utf8)
Move-Item -Force (Join-Path $dir "$sid.json.tmp") (Join-Path $dir "$sid.json")

$origFile = Join-Path $root "statusline-original.txt"
if (Test-Path $origFile) {
    $orig = ([IO.File]::ReadAllText($origFile)).Trim()
    if ($orig) { $raw | cmd /c $orig }
}
