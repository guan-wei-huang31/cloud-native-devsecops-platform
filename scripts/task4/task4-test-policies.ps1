# Task 4 - Test the Kyverno policies, one demo step per mode.
#   -Mode deny    : apply the 2 bad payment-service manifests -> both REJECTED (Enforce)
#   -Mode fix     : apply the corrected payment-service       -> created
#   -Mode audit   : apply fraud-detection without "app" label -> created, but recorded (Audit)
#   -Mode report  : wait for the PolicyReports, then show pass / fail per resource
#   -Mode cleanup : delete the policy-test namespace
# Prerequisite: .\scripts\task4\task4-apply-policies.ps1
# Usage:  .\scripts\task4\task4-test-policies.ps1 -Mode deny
#         .\scripts\task4\task4-test-policies.ps1 -Mode fix
#         .\scripts\task4\task4-test-policies.ps1 -Mode audit
#         .\scripts\task4\task4-test-policies.ps1 -Mode report
#         .\scripts\task4\task4-test-policies.ps1 -Mode cleanup

param(
    [Parameter(Mandatory = $true)]
    [ValidateSet("deny", "fix", "audit", "report", "cleanup")]
    [string]$Mode,
    [string]$Namespace = "policy-test",
    [int]$ReportTimeoutSec = 120
)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot\..\common.ps1"

$tests = "$RepoRoot\policies\tests"

# Applies a manifest that SHOULD be rejected by a specific Kyverno policy.
# It only counts as "rejected by Kyverno" when ALL three are true:
#   1. kubectl exits with an error
#   2. the error is an admission denial ("admission webhook ... denied the request")
#   3. the denial names the expected policy
# Any other error (cluster down, bad YAML, missing namespace ...) is reported in red
# as a real problem, so the demo cannot show a false "rejected" result.
function Invoke-ExpectReject([string]$Title, [string]$File, [string]$ExpectedPolicy) {
    Write-Title $Title
    Write-Host "> kubectl apply -f $File" -ForegroundColor Yellow
    $old = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $global:LASTEXITCODE = 0
    # 2>&1 + "$_": collect stdout and stderr as plain text (stderr holds the denial message)
    $output = (kubectl apply -f "$tests\$(Split-Path $File -Leaf)" 2>&1 | ForEach-Object { "$_" }) -join "`n"
    $code = $LASTEXITCODE
    $ErrorActionPreference = $old
    Write-Host $output

    $denied      = $output -match 'admission webhook .* denied the request'
    $rightPolicy = $output -match [regex]::Escape("Policy $ExpectedPolicy failed")
    if ($code -ne 0 -and $denied -and $rightPolicy) {
        Write-Host "  -> REJECTED by Kyverno policy '$ExpectedPolicy' (expected)" -ForegroundColor Green
    } elseif ($code -eq 0) {
        Write-Host "  -> NOT rejected! Are the policies applied? (task4-apply-policies.ps1)" -ForegroundColor Red
    } elseif ($denied) {
        Write-Host "  -> Rejected, but NOT by '$ExpectedPolicy' (see the message above)" -ForegroundColor Red
    } else {
        Write-Host "  -> Failed for another reason, not a Kyverno denial (see the error above)" -ForegroundColor Red
    }
}

# Result ("pass" / "fail" / $null) of one policy for one resource in this namespace's PolicyReports.
# (-o json prints an empty list instead of an error when there are no reports yet)
function Get-PolicyResult([string]$Kind, [string]$Name, [string]$Policy) {
    $reports = (kubectl get policyreport -n $Namespace -o json | ConvertFrom-Json).items
    foreach ($r in $reports) {
        if ($r.scope.kind -ne $Kind -or $r.scope.name -ne $Name) { continue }
        foreach ($x in $r.results) { if ($x.policy -eq $Policy) { return $x.result } }
    }
    return $null
}

$policyNames = "disallow-privileged-containers", "require-resource-limits", "require-app-label"

switch ($Mode) {

    "deny" {
        # For a clean demo the namespace should not contain payment-service yet
        if (Test-Command { kubectl get deployment payment-service -n $Namespace }) {
            Write-Host "Note: payment-service already exists in $Namespace (from an earlier run)." -ForegroundColor Red
            Write-Host "      For a clean demo run -Mode cleanup, then task4-apply-policies.ps1 again." -ForegroundColor Red
        }
        Invoke-ExpectReject "Test 1: Privileged Container (Enforce)" `
            "policies/tests/bad-privileged.yaml" "disallow-privileged-containers"
        Invoke-ExpectReject "Test 2: Missing CPU / Memory Limits (Enforce)" `
            "policies/tests/bad-no-limits.yaml" "require-resource-limits"
        # Nothing was created: the requests never reached the cluster
        Invoke-Step "Nothing Was Deployed" "kubectl get deployments -n $Namespace"
    }

    "fix" {
        Invoke-Step "Test 3: Corrected payment-service" "kubectl apply -f '$tests\good-deployment.yaml'"
        Invoke-Step "Wait for Rollout" "kubectl rollout status deployment/payment-service -n $Namespace --timeout=120s"
        Invoke-Step "Deployed" "kubectl get deployments,pods -n $Namespace"
    }

    "audit" {
        Invoke-Step "Test 4: Missing 'app' Label (Audit - allowed, but recorded)" `
            "kubectl apply -f '$tests\bad-no-label.yaml'"
        Invoke-Step "Deployed Anyway (Audit does not block)" "kubectl get deployments -n $Namespace --show-labels"
        Write-Host "`nThe violation appears in the PolicyReport after about 1 minute: -Mode report" -ForegroundColor Green
    }

    "report" {
        # Both test apps must be deployed and running first (-Mode fix and -Mode audit)
        foreach ($d in "payment-service", "fraud-detection") {
            if (-not (Test-Command { kubectl get deployment $d -n $Namespace })) {
                throw "Deployment $d not found. Run -Mode fix and -Mode audit first."
            }
        }
        Invoke-Step "Both Test Apps Running" "kubectl rollout status deployment/payment-service -n $Namespace --timeout=120s"
        Invoke-Step "" "kubectl rollout status deployment/fraud-detection -n $Namespace --timeout=120s"

        # The reports controller writes PolicyReports in the background (about 1 minute).
        # Wait for the two results the demo needs, not just for any report:
        #   payment-service : pass for all 3 policies (compliant)
        #   fraud-detection : fail for require-app-label (Audit violation)
        Write-Title "Wait for the Expected PolicyReport Results"
        Wait-Until {
            foreach ($p in $policyNames) {
                if ((Get-PolicyResult "Deployment" "payment-service" $p) -ne "pass") { return $false }
            }
            $true
        } "payment-service: pass for all 3 policies" $ReportTimeoutSec
        Wait-Until {
            (Get-PolicyResult "Deployment" "fraud-detection" "require-app-label") -eq "fail"
        } "fraud-detection: require-app-label = fail" $ReportTimeoutSec

        Invoke-Step "PolicyReports (pass / fail per resource)" `
            "kubectl get policyreport -n $Namespace -o custom-columns=KIND:.scope.kind,NAME:.scope.name,PASS:.summary.pass,FAIL:.summary.fail"

        Write-Title "Policy Results"
        Write-Host "> kubectl get policyreport -n $Namespace -o json  (results per policy)" -ForegroundColor Yellow
        $reports = (kubectl get policyreport -n $Namespace -o json | ConvertFrom-Json).items
        foreach ($r in $reports) {
            foreach ($x in $r.results) {
                $color = if ($x.result -eq "pass") { "Green" } else { "Red" }
                Write-Host ("  {0,-11} {1,-40} {2,-32} {3}" -f $r.scope.kind, $r.scope.name, $x.policy, $x.result) -ForegroundColor $color
            }
        }
    }

    "cleanup" {
        Invoke-Step "Delete Test Namespace" "kubectl delete namespace $Namespace"
    }
}
