# Task 2 - Expose Argo CD on localhost, log in with the argocd CLI, and verify it.
#   Part 1: port-forward svc/argocd-server -> argocd login
#   Part 2: Show Git repository connection / registered clusters
# Prerequisite: .\scripts\task2\task2-start-env.ps1 (cluster and Argo CD pods ready)
# Usage:  .\scripts\task2\task2-argocd-forwarding.ps1            (Argo CD on localhost:8080)
#         .\scripts\task2\task2-argocd-forwarding.ps1 -Port 8443

param(
    [int]$Port = 8080,
    [int]$TimeoutSec = 60
)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot\..\common.ps1"

# ============================ Part 1: Connect ================================

# --- Port-forward (stop any old one left from a previous run) ---
Get-CimInstance Win32_Process -Filter "Name='kubectl.exe'" |
    Where-Object { $_.CommandLine -match 'port-forward.*argocd-server' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
if (Test-LocalPort $Port) { throw "Port $Port is already used by another program. Re-run with -Port <other>." }

Invoke-Step "Argo CD Port-forward (localhost:$Port)" `
    "Start-Process kubectl -ArgumentList 'port-forward svc/argocd-server -n argocd $($Port):443' -WindowStyle Hidden"
Wait-Until { Test-LocalPort $Port } "port-forward on $Port" $TimeoutSec

# --- argocd login ---
$pwB64 = kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}"
if ($LASTEXITCODE -ne 0 -or -not $pwB64) { throw "Cannot read argocd-initial-admin-secret (deleted or password changed?)" }
$adminPw = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($pwB64))
Invoke-Step "Argo CD Login" `
    "argocd login localhost:$Port --username admin --password '$adminPw' --insecure" `
    "argocd login localhost:$Port --username admin --password ******** --insecure"

# ============================ Part 2: Verify =================================

Invoke-Step "Git Repository Connection"       "argocd repo list"
Invoke-Step "Registered Kubernetes Cluster"   "argocd cluster list"

Write-Host "`nArgo CD ready. UI: https://localhost:$Port" -ForegroundColor Green
