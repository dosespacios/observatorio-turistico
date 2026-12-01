<#
.SYNOPSIS
  Arranca el portal del observatorio en este ordenador (Serve-Portal.ps1) y abre el navegador cuando está listo.
  Dirección: http://localhost:8090/ . Para pararlo, cierra la ventana «Observatorio turístico» que se abre.
  Lo usa el acceso directo del escritorio.
#>
param([int]$Puerto = 8090)
$ErrorActionPreference = 'Stop'
$url = "http://localhost:$Puerto/"

function Test-Portal { try { Invoke-WebRequest $url -UseBasicParsing -TimeoutSec 2 | Out-Null; $true } catch { $false } }

if (-not (Test-Portal)) {
    Write-Host 'Arrancando el portal del observatorio...' -ForegroundColor Cyan
    $servidor = Join-Path $PSScriptRoot 'Serve-Portal.ps1'
    Start-Process powershell -ArgumentList '-NoExit', '-ExecutionPolicy', 'Bypass', '-Command',
        "`$Host.UI.RawUI.WindowTitle = 'Observatorio turístico (cierra esta ventana para pararlo)'; & '$servidor' -Puerto $Puerto"
    $limite = (Get-Date).AddSeconds(30)
    while (-not (Test-Portal) -and (Get-Date) -lt $limite) { Start-Sleep -Milliseconds 500 }
    if (-not (Test-Portal)) { Write-Host 'No ha arrancado: mira el mensaje de la otra ventana.' -ForegroundColor Yellow; Read-Host 'Pulsa Intro para cerrar'; exit 1 }
}
Start-Process $url
