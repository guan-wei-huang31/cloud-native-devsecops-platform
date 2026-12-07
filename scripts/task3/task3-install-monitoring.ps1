# Task 3 - Install Prometheus + Alertmanager + Grafana (kube-prometheus-stack) with Helm.
#   Part 1: add Helm repo -> install / upgrade the chart with monitoring\values.yaml
#   Part 2: show release, pods, services and the Prometheus Operator CRDs
# Safe to re-run: "helm upgrade --install" installs the first time and updates afterwards.
# Prerequisite: .\scripts\task2\task2-start-env.ps1 (cluster running)
# Usage:  .\scripts\task3\task3-install-monitoring.ps1

param(
    [string]$Release   = "monitoring",
    [string]$Namespace = "monitoring",
    [string]$Timeout   = "10m"
)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot\..\common.ps1"

$values = "$RepoRoot\monitoring\values.yaml"

if (-not (Get-Command helm -ErrorAction SilentlyContinue)) {
    throw "helm not found. Install it first: winget install Helm.Helm"
}

# ============================ Part 1: Install ================================

Invoke-Step "Add Helm Repository" `
    "helm repo add prometheus-community https://prometheus-community.github.io/helm-charts --force-update"
Invoke-Step "" "helm repo update prometheus-community"

# --wait: return only when all Deployments / StatefulSets are ready
Invoke-Step "Install kube-prometheus-stack" `
    "helm upgrade --install $Release prometheus-community/kube-prometheus-stack --namespace $Namespace --create-namespace -f '$values' --wait --timeout $Timeout"

# ============================ Part 2: Verify =================================

Invoke-Step "Helm Release"                "helm list -n $Namespace"
Invoke-Step "Monitoring Pods"             "kubectl get pods -n $Namespace"
Invoke-Step "Monitoring Services"         "kubectl get svc -n $Namespace"
Invoke-Step "Prometheus Operator CRDs"    "kubectl get crd -o name | Select-String 'monitoring.coreos.com'"

Write-Host "`nMonitoring stack ready." -ForegroundColor Green
Write-Host "  Prometheus   : svc/$Release-kube-prometheus-prometheus   (port 9090)"
Write-Host "  Alertmanager : svc/$Release-kube-prometheus-alertmanager (port 9093)"
Write-Host "  Grafana      : svc/$Release-grafana                      (port 80, login admin / admin)"
