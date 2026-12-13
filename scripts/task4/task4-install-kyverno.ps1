# Task 4 - Install the Kyverno policy engine with Helm.
#   Part 1: add Helm repo -> install / upgrade the chart with kyverno\values.yaml
#   Part 2: check the installed version supports ValidatingPolicy (policies.kyverno.io/v1)
#   Part 3: show release, pods, CRDs and the admission webhooks Kyverno registered
# The chart version is pinned: policies/ uses ValidatingPolicy policies.kyverno.io/v1,
# which needs Kyverno v1.17.0 or newer. Chart 3.10.0 = Kyverno v1.20.0 (tested).
# Safe to re-run: "helm upgrade --install" installs the first time and updates afterwards.
# Prerequisite: .\scripts\task2\task2-start-env.ps1 (cluster running)
# Next: .\scripts\task4\task4-apply-policies.ps1
# Usage:  .\scripts\task4\task4-install-kyverno.ps1

param(
    [string]$Release   = "kyverno",
    [string]$Namespace = "kyverno",
    [string]$ChartVersion = "3.10.0",   # Kyverno v1.20.0
    [string]$Timeout   = "10m"
)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot\..\common.ps1"

$values = "$RepoRoot\kyverno\values.yaml"

if (-not (Get-Command helm -ErrorAction SilentlyContinue)) {
    throw "helm not found. Install it first: winget install Helm.Helm"
}

# ============================ Part 1: Install ================================

Invoke-Step "Add Helm Repository" "helm repo add kyverno https://kyverno.github.io/kyverno/ --force-update"
Invoke-Step ""                    "helm repo update kyverno"

# --wait: return only when all Kyverno controllers are ready
Invoke-Step "Install Kyverno" `
    "helm upgrade --install $Release kyverno/kyverno --version $ChartVersion --namespace $Namespace --create-namespace -f '$values' --wait --timeout $Timeout"

# ============================ Part 2: API compatibility =====================

# The policies need the ValidatingPolicy CRD with version v1 served (Kyverno >= v1.17.0)
Invoke-Step "Kyverno Version (CHART / APP VERSION)" "helm list -n $Namespace"
Invoke-Step "ValidatingPolicy API (policies.kyverno.io/v1)" `
    "kubectl get crd validatingpolicies.policies.kyverno.io -o custom-columns=VERSIONS:.spec.versions[*].name,SERVED:.spec.versions[*].served"
# (read the CRD as JSON: Windows PowerShell 5.1 strips the quotes a jsonpath filter needs)
$crd    = kubectl get crd validatingpolicies.policies.kyverno.io -o json | ConvertFrom-Json
$served = $false
foreach ($v in $crd.spec.versions) { if ($v.name -eq "v1" -and $v.served) { $served = $true } }
if (-not $served) {
    throw "ValidatingPolicy policies.kyverno.io/v1 is not available. Kyverno v1.17.0+ is required (chart $ChartVersion)."
}
Write-Host "  ValidatingPolicy v1 is supported" -ForegroundColor Green

# ============================ Part 3: Verify =================================

# admission = blocks violations, background = existing resources, cleanup, reports = PolicyReports
Invoke-Step "Kyverno Pods"   "kubectl get pods -n $Namespace"
Invoke-Step "Kyverno CRDs"   "kubectl get crd -o name | Select-String 'kyverno.io|policyreport'"
# Kyverno registers itself with the API server as a validating / mutating admission webhook
Invoke-Step "Admission Webhooks" "kubectl get validatingwebhookconfigurations,mutatingwebhookconfigurations -l webhook.kyverno.io/managed-by=kyverno"

Write-Host "`nKyverno ready. Next: .\scripts\task4\task4-apply-policies.ps1" -ForegroundColor Green
