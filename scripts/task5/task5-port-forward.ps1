# Task 5 - Open the Argo Rollouts dashboard and the demo app UI on localhost.
#   Rollouts dashboard : kubectl argo rollouts dashboard   -> http://localhost:3100
#   Canary app UI      : kubectl proxy (API server proxy)  -> http://localhost:8001/.../canary-app:80/proxy/
#   Blue/Green UIs     : same kubectl proxy                -> .../blue-green-active:80/proxy/  and  .../blue-green-preview:80/proxy/
#
# Why kubectl proxy and not kubectl port-forward for the app?
#   "kubectl port-forward svc/..." connects to ONE pod only, so the page would always show
#   one color. Through "kubectl proxy" the API server picks a pod for EVERY request, so the
#   page shows the real split between stable and canary pods (e.g. 20% yellow, 80% blue).
#
# Both run as hidden background processes; re-running the script replaces the old ones.
# Prerequisite: task5-install-rollouts.ps1, task5-create-canary-app.ps1 / task5-create-bluegreen-app.ps1
# Usage:  .\scripts\task5\task5-port-forward.ps1
# Stop:   Get-Process kubectl, kubectl-argo-rollouts | Stop-Process

param(
    [int]$DashboardPort = 3100,
    [int]$ProxyPort     = 8001
)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot\..\common.ps1"

$proxyBase  = "http://localhost:$ProxyPort/api/v1/namespaces"
$canaryUrl  = "$proxyBase/canary-app/services/canary-app:80/proxy/"
$activeUrl  = "$proxyBase/blue-green-app/services/blue-green-active:80/proxy/"
$previewUrl = "$proxyBase/blue-green-app/services/blue-green-preview:80/proxy/"

# Sends $Count requests to <url>color and prints how many returned each color.
function Show-ColorSplit([string]$Title, [string]$Url, [int]$Count = 20) {
    Write-Title $Title
    Write-Host "> $Count x GET $($Url)color" -ForegroundColor Yellow
    $split = @{}
    foreach ($i in 1..$Count) {
        $color = (Invoke-WebRequest -UseBasicParsing "$($Url)color").Content.Trim().Trim('"')
        $split[$color] = 1 + $split[$color]
    }
    foreach ($c in $split.Keys) { Write-Host ("  {0,-8} {1,2} / {2}" -f $c, $split[$c], $Count) }
}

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

# Each request goes through the Service, so the colors show which version answers.
if (Test-Command { kubectl get rollout canary-app -n canary-app }) {
    Show-ColorSplit "Canary: traffic split (stable vs canary)" $canaryUrl
}
if (Test-Command { kubectl get rollout blue-green-app -n blue-green-app }) {
    Show-ColorSplit "Blue/Green: active (production)" $activeUrl 5
    Show-ColorSplit "Blue/Green: preview (new version)" $previewUrl 5
}

Write-Host "`nUIs ready:" -ForegroundColor Green
Write-Host "  Rollouts dashboard : http://localhost:$DashboardPort"
Write-Host "  Canary app         : $canaryUrl"
Write-Host "  Blue/Green active  : $activeUrl"
Write-Host "  Blue/Green preview : $previewUrl"
