# Task 2 - Create the Argo CD Application via CLI
# Prerequisite: .\scripts\task2\task2-argocd-forwarding.ps1 (port-forward + argocd login)
# Usage:  .\scripts\task2\task2-create-app-cli.ps1

$ErrorActionPreference = "Stop"
. "$PSScriptRoot\..\common.ps1"

$app = "gitops-app"

# Get the repo URL from git and convert SSH form (git@<host-alias>:owner/repo.git)
# to HTTPS, because Argo CD cannot resolve a local SSH host alias such as "github-guan".
Write-Title "Git Repository URL"
$repo = git remote get-url origin
if ($repo -match '^git@[^:]+:(.+)$') {
    $repo = "https://github.com/$($Matches[1])"
}
Write-Host "Repo URL: $repo"

# Skip creation if the Application already exists, so the script is safe to re-run.
# Note: Argo CD answers "permission denied" (not "not found") for an app that does not exist.
if (Test-Command { argocd app get $app }) {
    Write-Title "Application '$app': already exists"
} else {
    $create = @(
        "argocd app create $app"
        "--repo $repo"
        "--revision main"
        "--path apps/gitops-app"
        "--dest-server https://kubernetes.default.svc"
        "--dest-namespace gitops-app"
        "--project default"
        "--sync-policy manual"
        "--sync-option CreateNamespace=true"
    ) -join " "
    Invoke-Step "Create Argo CD Application" $create
}

# Show the Application (expected: OutOfSync / Missing until first sync)
Invoke-Step "Application Status" "argocd app get $app"
