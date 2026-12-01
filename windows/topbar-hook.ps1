# Claude TOPBAR (Windows) — hook do Claude Code.
# Uso: topbar-hook.ps1 idle|working|waiting|done|end   (o JSON do evento chega pela entrada)
# Grava ~/.claude/topbar/sessions/<id> como "estado since workStart updated ferramenta"
# e ~/.claude/topbar/meta/<id> com transcript, pasta, app, processos, projeto e branch.
# Não pode imprimir nada: a saída do UserPromptSubmit entraria no prompt.
param([string]$state = "working")
$ErrorActionPreference = "SilentlyContinue"
[Console]::InputEncoding = New-Object System.Text.UTF8Encoding $false
$utf8 = New-Object System.Text.UTF8Encoding $false

$root = Join-Path $env:USERPROFILE ".claude\topbar"
$sessDir = Join-Path $root "sessions"; $metaDir = Join-Path $root "meta"
New-Item -ItemType Directory -Force -Path $sessDir, $metaDir | Out-Null

$ev = $null
try { $ev = [Console]::In.ReadToEnd() | ConvertFrom-Json } catch {}
$sid = if ($ev -and $ev.session_id) { ($ev.session_id -replace '[^A-Za-z0-9_-]', '') } else { "default" }
$tool = if ($ev -and $ev.tool_name) { ($ev.tool_name -replace '[^A-Za-z0-9_.-]', '') } else { "" }
$file = Join-Path $sessDir $sid
$meta = Join-Path $metaDir $sid

if ($state -eq "end") { Remove-Item -Force $file, $meta; exit 0 }

if ($ev -and $ev.transcript_path) {
    $cwd = "$($ev.cwd)"
    $old = if (Test-Path $meta) { [IO.File]::ReadAllLines($meta) } else { @() }
    $app = if ($old.Count -gt 2) { $old[2] } else { "" }
    $pids = if ($old.Count -gt 3) { $old[3] } else { "" }
    if (-not $pids) {
        # Processos acima deste (uma vez por sessão): para o clique trazer a janela certa.
        $chain = @(); $p = $PID
        for ($i = 0; $i -lt 15 -and $p -gt 4; $i++) {
            $proc = Get-CimInstance Win32_Process -Filter "ProcessId=$p"
            if (-not $proc) { break }
            $p = [int]$proc.ParentProcessId
            if ($p -gt 4) { $chain += $p }
        }
        $pids = $chain -join " "
    }
    $project = Split-Path -Leaf $cwd; $branch = ""
    if ($cwd -and (Get-Command git -ErrorAction SilentlyContinue)) {
        $info = @(git -C "$cwd" rev-parse --show-toplevel --git-common-dir --symbolic-full-name HEAD 2>$null)
        if ($info.Count -ge 1 -and $info[0]) { $project = Split-Path -Leaf $info[0] }
        if ($info.Count -ge 2 -and $info[1] -match '[\\/]\.git$' -and [IO.Path]::IsPathRooted($info[1])) {
            $project = Split-Path -Leaf (Split-Path -Parent $info[1])   # worktree → repo principal
        }
        if ($info.Count -ge 3 -and $info[2] -like "refs/heads/*") { $branch = $info[2].Substring(11) }
    }
    $lines = @("$($ev.transcript_path)", $cwd, $app, $pids, $project, $branch)
    [IO.File]::WriteAllText($meta, (($lines -join "`n") + "`n"), $utf8)
}

$now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
$prev = ""; $psince = $now; $pwork = $now
if (Test-Path $file) {
    $f = ([IO.File]::ReadAllText($file)).Trim().Split(" ")
    if ($f.Count -ge 3) { $prev = $f[0]; $psince = $f[1]; $pwork = $f[2] }
}
$since = $now; $work = $now
if (($prev -eq "working" -or $prev -eq "waiting") -and $state -ne "idle") { $work = $pwork }
if ($prev -eq $state) { $since = $psince }

[IO.File]::WriteAllText("$file.tmp", "$state $since $work $now $tool`n", $utf8)
Move-Item -Force "$file.tmp" $file
exit 0
