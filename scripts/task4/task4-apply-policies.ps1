# Task 4 - Apply the three Kyverno policies and create the test namespace.
#   Part 1: apply 2 Enforce policies (privileged, limits) + 1 Audit policy (app label)
#   Part 2: wait until Kyverno reports every policy as ready, then list them
#   Part 3: create the policy-test namespace used by task4-test-policies.ps1
# Safe to re-run: kubectl apply only changes what differs from the files in Git.
# Prerequisite: .\scripts\task4\task4-install-kyverno.ps1
# Next: .\scripts\task4\task4-test-policies.ps1 -Mode deny
# Usage:  .\scripts\task4\task4-apply-policies.ps1

$ErrorActionPreference = "Stop"
. "$PSScriptRoot\..\common.ps1"

$policies = @(
    "$RepoRoot\policies\disallow-privileged.yaml"       # Enforce (Deny)
    "$RepoRoot\policies\require-resource-limits.yaml"   # Enforce (Deny)
    "$RepoRoot\policies\require-labels.yaml"            # Audit
)
$names = "disallow-privileged-containers", "require-resource-limits", "require-app-label"

# ============================ Part 1: Apply policies ========================

foreach ($p in $policies) {
    Invoke-Step "Apply Policy: $(Split-Path $p -Leaf)" "kubectl apply -f '$p'"
}

# ============================ Part 2: Verify ================================

# Kyverno compiles each policy and marks it ready; only then does it check requests.
Write-Title "Wait for Kyverno to Load the Policies"
foreach ($n in $names) {
    Wait-Until {
        (kubectl get validatingpolicy $n -o jsonpath='{.status.conditionStatus.ready}') -eq "true"
    } "policy $n" 60
}

# ACTIONS: Deny = Enforce (reject), Audit = allow but record in a PolicyReport
Invoke-Step "Kyverno Policies" `
    "kubectl get validatingpolicy -o custom-columns=NAME:.metadata.name,ACTIONS:.spec.validationActions,READY:.status.conditionStatus.ready"

# ============================ Part 3: Test namespace ========================

Invoke-Step "Create Test Namespace" "kubectl apply -f '$RepoRoot\policies\tests\namespace.yaml'"

Write-Host "`nPolicies active. Next: .\scripts\task4\task4-test-policies.ps1 -Mode deny" -ForegroundColor Green
