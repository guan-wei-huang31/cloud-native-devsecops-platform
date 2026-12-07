# Task 3 - Open the Prometheus / Grafana / Alertmanager web UIs on localhost.
# Each port-forward runs as a hidden background process; re-running the script
# replaces the old ones, so it is safe to run again if a forward has died.
# Prerequisite: .\scripts\task3\task3-install-monitoring.ps1
# Usage:  .\scripts\task3\task3-port-forward.ps1
#         .\scripts\task3\task3-port-forward.ps1 -GrafanaPort 3001
# Stop all forwards:  Get-Process kubectl | Stop-Process

param(
    [string]$Namespace        = "monitoring",
    [string]$Release          = "monitoring",
    [int]$PrometheusPort      = 9090,
    [int]$GrafanaPort         = 3000,
    [int]$AlertmanagerPort    = 9093
)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot\..\common.ps1"

# ============================ Part 1: Port-forward ===========================

Start-PortForward -Namespace $Namespace -Service "$Release-kube-prometheus-prometheus" `
    -LocalPort $PrometheusPort -RemotePort 9090 -Title "Prometheus (localhost:$PrometheusPort)"

Start-PortForward -Namespace $Namespace -Service "$Release-grafana" `
    -LocalPort $GrafanaPort -RemotePort 80 -Title "Grafana (localhost:$GrafanaPort)"

Start-PortForward -Namespace $Namespace -Service "$Release-kube-prometheus-alertmanager" `
    -LocalPort $AlertmanagerPort -RemotePort 9093 -Title "Alertmanager (localhost:$AlertmanagerPort)"

# ============================ Part 2: Verify =================================

# Each UI has a health endpoint; a 200 response proves the forward reaches the app.
Invoke-Step "Prometheus Health"   "(Invoke-WebRequest -UseBasicParsing http://localhost:$PrometheusPort/-/healthy).Content"
Invoke-Step "Grafana Health"      "(Invoke-WebRequest -UseBasicParsing http://localhost:$GrafanaPort/api/health).Content"
Invoke-Step "Alertmanager Health" "(Invoke-WebRequest -UseBasicParsing http://localhost:$AlertmanagerPort/-/healthy).Content"

Write-Host "`nMonitoring UIs ready:" -ForegroundColor Green
Write-Host "  Prometheus   : http://localhost:$PrometheusPort"
Write-Host "  Grafana      : http://localhost:$GrafanaPort   (admin / admin)"
Write-Host "  Alertmanager : http://localhost:$AlertmanagerPort"
