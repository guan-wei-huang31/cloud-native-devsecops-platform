# Task 5 - Install Argo Rollouts (controller + CRDs) with Helm, and the kubectl plugin.
#   Part 1: add Helm repo -> install / upgrade the chart with argo-rollouts\values.yaml
#   Part 2: install the "kubectl argo rollouts" plugin if it is missing
#   Part 3: show release, pods, services, CRDs and the plugin version
# Safe to re-run: "helm upgrade --install" installs the first time and updates afterwards.
# Prerequisite: .\scripts\task2\task2-start-env.ps1 (cluster running)
# Usage:  .\scripts\task5\task5-install-rollouts.ps1

param(
    [string]$Release   = "argo-rollouts",
    [string]$Namespace = "argo-rollouts",
    [string]$Timeout   = "5m",
    # Folder for kubectl-argo-rollouts.exe; it must be in PATH. Default: the folder of argocd.exe.
    [string]$PluginDir = ""
)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot\..\common.ps1"

$values = "$RepoRoot\argo-rollouts\values.yaml"

if (-not (Get-Command helm -ErrorAction SilentlyContinue)) {
    throw "helm not found. Install it first: winget install Helm.Helm"
}

# ============================ Part 1: Install controller =====================

Invoke-Step "Add Helm Repository" "helm repo add argo https://argoproj.github.io/argo-helm --force-update"
Invoke-Step ""                    "helm repo update argo"

# --wait: return only when the controller Deployment is ready
Invoke-Step "Install Argo Rollouts" `
    "helm upgrade --install $Release argo/argo-rollouts --namespace $Namespace --create-namespace -f '$values' --wait --timeout $Timeout"

# ============================ Part 2: kubectl plugin =========================

# kubectl runs any "kubectl-<name>.exe" in PATH as "kubectl <name>", so the plugin is just one exe.
if (Test-Command { kubectl argo rollouts version }) {
    Write-Title "kubectl argo rollouts plugin: already installed"
} else {
    if (-not $PluginDir) {
        $argocd = Get-Command argocd -ErrorAction SilentlyContinue
        if (-not $argocd) { throw "Cannot pick a folder in PATH for the plugin. Re-run with -PluginDir <folder in PATH>." }
        $PluginDir = Split-Path $argocd.Source
    }
    $pluginExe = Join-Path $PluginDir "kubectl-argo-rollouts.exe"
    Invoke-Step "Install kubectl argo rollouts plugin" `
        "Invoke-WebRequest -UseBasicParsing https://github.com/argoproj/argo-rollouts/releases/latest/download/kubectl-argo-rollouts-windows-amd64 -OutFile '$pluginExe'"
}

# ============================ Part 3: Verify =================================

Invoke-Step "Helm Release"           "helm list -n $Namespace"
Invoke-Step "Argo Rollouts Pods"     "kubectl get pods -n $Namespace"
Invoke-Step "Argo Rollouts Services" "kubectl get svc -n $Namespace"
Invoke-Step "Argo Rollouts CRDs"     "kubectl get crd -o name | Select-String 'argoproj.io' | Select-String -NotMatch 'application'"
Invoke-Step "kubectl Plugin"         "kubectl argo rollouts version"

Write-Host "`nArgo Rollouts ready." -ForegroundColor Green
Write-Host "  Dashboard : kubectl argo rollouts dashboard   -> http://localhost:3100"
Write-Host "  Metrics   : svc/$Release-metrics -n $Namespace (port 8090, scraped in Task 6)"
