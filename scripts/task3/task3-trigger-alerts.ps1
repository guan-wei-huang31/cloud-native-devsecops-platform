# Task 3 - Trigger the Argo CD alerts, then restore the app from Git.
#   -Mode drift   : edit the live Deployment (replicas) -> OutOfSync -> ArgoCDAppOutOfSync fires
#   -Mode delete  : delete the app's Deployment + Service -> Missing -> ArgoCDAppNotHealthy fires
#                   (Argo CD v3 only reports the app as Missing when ALL its resources are gone;
#                    deleting just one of them leaves the app Healthy)
#   -Mode restore : argocd app sync (Git = source of truth) -> Synced + Healthy -> alerts resolve
# Alerts fire about 20 s after drift / delete; watch them in the Prometheus and Alertmanager UIs.
# Usage:  .\scripts\task3\task3-trigger-alerts.ps1 -Mode drift
#         .\scripts\task3\task3-trigger-alerts.ps1 -Mode delete
#         .\scripts\task3\task3-trigger-alerts.ps1 -Mode restore

param(
    [Parameter(Mandatory = $true)]
    [ValidateSet("drift", "delete", "restore")]
    [string]$Mode,
    [string]$App          = "gitops-app",
    [string]$AppNamespace = "gitops-app"
)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot\..\common.ps1"

switch ($Mode) {
    "drift" {
        # Manual change directly in the cluster (not in Git) -> configuration drift
        Invoke-Step "Simulate Configuration Drift" "kubectl scale deployment $App -n $AppNamespace --replicas=5"
        Invoke-Step "Live Deployment"              "kubectl get deployment $App -n $AppNamespace"
    }
    "delete" {
        # Delete the resources managed by Argo CD -> application health becomes Missing
        Invoke-Step "Simulate Degraded Health" "kubectl delete deployment,service $App -n $AppNamespace"
        Invoke-Step "Live Resources"           "kubectl get deployment,service -n $AppNamespace"
    }
    "restore" {
        # Git is the source of truth: sync re-applies the desired state
        Invoke-Step "Restore Desired State from Git" "argocd app sync $App"
        Invoke-Step "Live Resources"                 "kubectl get deployment,service -n $AppNamespace"
    }
}

Invoke-Step "Argo CD Application Status" "argocd app get $App"

Write-Host "`nCheck the alerts (about 20 s after drift / delete):" -ForegroundColor Green
Write-Host "  Prometheus   : http://localhost:9090/alerts"
Write-Host "  Alertmanager : http://localhost:9093"
