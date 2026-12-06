# Task 2 - Start the environment (after a reboot) and verify it.
#   Part 1: Docker Desktop -> Minikube -> wait for node and Argo CD pods
#   Part 2: Show cluster / namespaces / Argo CD pods
# Every step that is already running is skipped, so the script is safe to re-run.
# Next: .\scripts\task2\task2-argocd-forwarding.ps1  (port-forward + argocd login)
# Usage:  .\scripts\task2\task2-start-env.ps1

param(
    [int]$TimeoutSec = 300
)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot\..\common.ps1"

# ============================ Part 1: Start ==================================

# --- Docker Desktop ---
if (-not (Test-Command { docker info })) {
    Invoke-Step "Start Docker Desktop" "Start-Process '$env:ProgramFiles\Docker\Docker\Docker Desktop.exe'"
    Wait-Until { Test-Command { docker info } } "Docker engine" $TimeoutSec
} else {
    Write-Title "Docker Desktop: already running"
}

# --- Minikube ---
if (-not (Test-Command { minikube status })) {
    Invoke-Step "Start Minikube" "minikube start --driver=docker"
} else {
    Write-Title "Minikube: already running"
}
Invoke-Step "Wait for Cluster" "kubectl config use-context minikube"
Invoke-Step ""                 "kubectl wait --for=condition=Ready node --all --timeout=$($TimeoutSec)s"
Invoke-Step "Wait for Argo CD" "kubectl wait --for=condition=Ready pod --all -n argocd --timeout=$($TimeoutSec)s"

# ============================ Part 2: Verify =================================

Invoke-Step "Kubernetes Cluster"  "kubectl get nodes"
Invoke-Step "Namespaces"          "kubectl get namespaces"
Invoke-Step "Argo CD Bootstrap"   "kubectl get pods -n argocd"

Write-Host "`nCluster ready. Next: .\scripts\task2\task2-argocd-forwarding.ps1" -ForegroundColor Green
