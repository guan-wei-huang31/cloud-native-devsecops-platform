# Task 2 - Create the Argo CD Application via CLI
# Prerequisite: already logged in with `argocd login ...`

$ErrorActionPreference = "Stop"

# Get the repo URL from git and convert SSH form (git@<host-alias>:owner/repo.git)
# to HTTPS, because Argo CD cannot resolve a local SSH host alias such as "github-guan".
$repo = git remote get-url origin
if ($repo -match '^git@[^:]+:(.+)$') {
    $repo = "https://github.com/$($Matches[1])"
}
Write-Host "Repo URL: $repo"

argocd app create gitops-app `
  --repo $repo `
  --revision main `
  --path apps/gitops-app `
  --dest-server https://kubernetes.default.svc `
  --dest-namespace gitops-app `
  --project default `
  --sync-policy manual `
  --sync-option CreateNamespace=true

# Show the new Application (expected: OutOfSync / Missing until first sync)
argocd app get gitops-app
