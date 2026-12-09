# Task 5 - Create the blue-green-app Argo CD Application via CLI and deploy the first version.
#   Part 1: check the manifests are pushed -> argocd app create (skipped if it exists)
#   Part 2: argocd app sync -> wait until the Rollout is Healthy
#   Part 3: show the Rollout and the active / preview Services
# Prerequisites: task2-argocd-forwarding.ps1 (argocd login), task5-install-rollouts.ps1,
#                apps/blue-green-app committed AND pushed (Argo CD reads from GitHub, not from this PC).
# Usage:  .\scripts\task5\task5-create-bluegreen-app.ps1

$ErrorActionPreference = "Stop"
. "$PSScriptRoot\..\common.ps1"

$app       = "blue-green-app"
$path      = "apps/blue-green-app"
$namespace = "blue-green-app"

# ============================ Part 1: Create ================================

Write-Title "Git Repository URL"
$repo = Get-RepoHttpsUrl
Write-Host "Repo URL: $repo"

# Argo CD clones from GitHub, so the manifests must already be in origin/main.
if (-not (git ls-tree --name-only origin/main -- "$path/rollout.yaml")) {
    throw "$path is not in origin/main yet. Commit and push it first (git push), then re-run."
}

# Argo CD answers "permission denied" (not "not found") for an app that does not exist.
if (Test-Command { argocd app get $app }) {
    Write-Title "Application '$app': already exists"
} else {
    $create = @(
        "argocd app create $app"
        "--repo $repo"
        "--revision main"
        "--path $path"
        "--dest-server https://kubernetes.default.svc"
        "--dest-namespace $namespace"
        "--project default"
        "--sync-policy manual"
        "--sync-option CreateNamespace=true"
    ) -join " "
    Invoke-Step "Create Argo CD Application" $create
}

# ============================ Part 2: Deploy ================================

Invoke-Step "Sync (deploy the version in Git)" "argocd app sync $app"
Invoke-Step "Wait for Rollout"                 "kubectl argo rollouts status $app -n $namespace --timeout 180s"

# ============================ Part 3: Verify ================================

Invoke-Step "Argo CD Application"      "argocd app get $app"
Invoke-Step "Rollout (active version)" "kubectl argo rollouts get rollout $app -n $namespace"
# Both Services point to the same pods until an update starts
Invoke-Step "Active / Preview Services" "kubectl get svc -n $namespace -o wide"

Write-Host "`nBlue/Green app deployed. Next: .\scripts\task5\task5-port-forward.ps1" -ForegroundColor Green
