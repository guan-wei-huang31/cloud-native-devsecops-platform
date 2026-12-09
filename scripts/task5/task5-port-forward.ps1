# Task 5 - Open the Argo Rollouts dashboard and the demo app UI on localhost.
#   Rollouts dashboard : kubectl argo rollouts dashboard   -> http://localhost:3100
#   Canary app UI      : kubectl proxy (API server proxy)  -> http://localhost:8001/.../canary-app:80/proxy/
#
# Why kubectl proxy and not kubectl port-forward for the app?
#   "kubectl port-forward svc/..." connects to ONE pod only, so the page would always show
#   one color. Through "kubectl proxy" the API server picks a pod for EVERY request, so the
#   page shows the real split between stable and canary pods (e.g. 20% yellow, 80% blue).
#
# Both run as hidden background processes; re-running the script replaces the old ones.
# Prerequisite: task5-install-rollouts.ps1, task5-create-canary-app.ps1
# Usage:  .\scripts\task5\task5-port-forward.ps1
# Stop:   Get-Process kubectl, kubectl-argo-rollouts | Stop-Process

param(
    [int]$DashboardPort = 3100,
    [int]$ProxyPort     = 8001
)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot\..\common.ps1"

$canaryUrl = "http://localhost:$ProxyPort/api/v1/namespaces/canary-app/services/canary-app:80/proxy/"

# Stops old background processes whose command line matches $Pattern (from a previous run).
function Stop-OldProcess([string]$Pattern) {
    Get-CimInstance Win32_Process -Filter "Name='kubectl.exe' OR Name='kubectl-argo-rollouts.exe'" |
        Where-Object { $_.CommandLine -match $Pattern } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    Start-Sleep -Milliseconds 500
}

# ============================ Part 1: Start =================================

Stop-OldProcess "rollouts dashboard"
Invoke-Step "Argo Rollouts Dashboard (localhost:$DashboardPort)" `
    "Start-Process kubectl -ArgumentList 'argo rollouts dashboard --port $DashboardPort' -WindowStyle Hidden"
Wait-Until { Test-LocalPort $DashboardPort } "localhost:$DashboardPort" 60

Stop-OldProcess "proxy --port=$ProxyPort"
Invoke-Step "kubectl proxy for the demo app (localhost:$ProxyPort)" `
    "Start-Process kubectl -ArgumentList 'proxy --port=$ProxyPort' -WindowStyle Hidden"
Wait-Until { Test-LocalPort $ProxyPort } "localhost:$ProxyPort" 60

# ============================ Part 2: Verify ================================

# 20 requests through the Service: the colors show how traffic is split between versions.
Write-Title "Canary Traffic Split (20 requests to /color)"
Write-Host "> 20 x GET $($canaryUrl)color" -ForegroundColor Yellow
$count = @{}
foreach ($i in 1..20) {
    $color = (Invoke-WebRequest -UseBasicParsing "$($canaryUrl)color").Content.Trim().Trim('"')
    $count[$color] = 1 + $count[$color]
}
foreach ($c in $count.Keys) { Write-Host ("  {0,-8} {1,2} / 20" -f $c, $count[$c]) }

Write-Host "`nUIs ready:" -ForegroundColor Green
Write-Host "  Rollouts dashboard : http://localhost:$DashboardPort"
Write-Host "  Canary app         : $canaryUrl"
