# Claude TOPBAR (Windows) — instalador.
#   powershell -ExecutionPolicy Bypass -File windows\instalar.ps1            instala e abre
#   powershell -ExecutionPolicy Bypass -File windows\instalar.ps1 -Login     idem, e abre sozinho ao entrar no Windows
#   powershell -ExecutionPolicy Bypass -File windows\instalar.ps1 -Remover   desinstala tudo
param([switch]$Login, [switch]$Remover)
$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$appDir = Join-Path $env:LOCALAPPDATA "ClaudeTopBar"
$exe = Join-Path $appDir "ClaudeTopBar.exe"
$root = Join-Path $env:USERPROFILE ".claude\topbar"
$startup = Join-Path ([Environment]::GetFolderPath("Startup")) "Claude TOPBAR.lnk"

Get-Process ClaudeTopBar -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Milliseconds 300

if ($Remover) {
    if (Test-Path $exe) { & $exe --remover-hooks }
    Remove-Item -Force -Recurse -ErrorAction SilentlyContinue $appDir, $root, $startup
    Write-Host "Claude TOPBAR removido."
    exit 0
}

# 1) Compila com o csc.exe do .NET Framework (já vem no Windows 10/11).
$csc = Join-Path $env:WINDIR "Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if (-not (Test-Path $csc)) { $csc = Join-Path $env:WINDIR "Microsoft.NET\Framework\v4.0.30319\csc.exe" }
if (-not (Test-Path $csc)) { throw "Não achei o csc.exe do .NET Framework 4. Ative o .NET Framework 4.8 em 'Recursos do Windows'." }
New-Item -ItemType Directory -Force -Path $appDir, $root | Out-Null
$sources = @("Mascot.cs", "Core.cs", "App.cs", "Setup.cs") | ForEach-Object { Join-Path $here $_ }
& $csc /nologo /optimize+ /target:winexe /codepage:65001 "/out:$exe" `
    /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.Web.Extensions.dll /r:System.Core.dll /r:Microsoft.CSharp.dll `
    $sources
if ($LASTEXITCODE -ne 0) { throw "A compilação falhou." }

# 2) Hooks do Claude Code.
Copy-Item -Force (Join-Path $here "topbar-hook.ps1"), (Join-Path $here "topbar-statusline.ps1") $root
& $exe --instalar-hooks | Write-Host
if ($LASTEXITCODE -ne 0) { throw "Não consegui editar o settings.json." }

# 3) Abrir ao entrar no Windows (opcional).
if ($Login) {
    $sh = New-Object -ComObject WScript.Shell
    $lnk = $sh.CreateShortcut($startup); $lnk.TargetPath = $exe; $lnk.Save()
    Write-Host "O Claude TOPBAR vai abrir sozinho quando você entrar no Windows."
}

Start-Process $exe
Write-Host "Claude TOPBAR rodando — olhe o topo da tela."
