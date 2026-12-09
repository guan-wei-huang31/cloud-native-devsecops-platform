# Shared helpers for all task scripts.
# Load it at the top of a script with:   . "$PSScriptRoot\..\common.ps1"

# Repository root (this file lives in <root>\scripts), e.g. for "$RepoRoot\monitoring\values.yaml".
$RepoRoot = (Resolve-Path "$PSScriptRoot\..").Path

# Prints the command before running it, so the video shows which CLI produced the output.
# $Display lets us hide secrets (e.g. the password) in the printed line.
# Throws if a native command (kubectl, argocd, minikube ...) exits with a non-zero code.
function Invoke-Step {
    param(
        [string]$Title,
        [string]$Command,
        [string]$Display = $Command
    )
    if ($Title) { Write-Title $Title }
    Write-Host "> $Display" -ForegroundColor Yellow
    $global:LASTEXITCODE = 0
    Invoke-Expression $Command
    if ($LASTEXITCODE -ne 0) { throw "Command failed (exit $LASTEXITCODE): $Display" }
}

function Write-Title([string]$Title) {
    Write-Host "`n=== $Title ===" -ForegroundColor Cyan
}

# Re-runs $Check every 5 seconds until it returns $true, or throws after $TimeoutSec.
function Wait-Until {
    param(
        [scriptblock]$Check,
        [string]$What,
        [int]$TimeoutSec = 300
    )
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    while (-not (& $Check)) {
        if ((Get-Date) -gt $deadline) { throw "Timed out waiting for $What" }
        Write-Host "  waiting for $What ..." -ForegroundColor DarkGray
        Start-Sleep -Seconds 5
    }
    Write-Host "  $What is ready" -ForegroundColor Green
}

# Runs a native command silently and returns $true if it exited with code 0.
# Use this for "is it running / does it exist?" checks. In Windows PowerShell 5.1,
# redirecting a native command's stderr while $ErrorActionPreference = "Stop"
# turns the stderr text into a terminating error, so we relax it here.
function Test-Command([scriptblock]$Command) {
    $oldPref = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $global:LASTEXITCODE = 0
        & $Command *> $null
        return ($LASTEXITCODE -eq 0)
    } catch {
        return $false
    } finally {
        $ErrorActionPreference = $oldPref
    }
}

# Starts "kubectl port-forward svc/<Service> <LocalPort>:<RemotePort>" in a hidden background
# process and waits until the local port accepts connections.
# Any old port-forward for the same Service (from a previous run) is stopped first.
function Start-PortForward {
    param(
        [string]$Namespace,
        [string]$Service,
        [int]$LocalPort,
        [int]$RemotePort,
        [string]$Title = "Port-forward $Service (localhost:$LocalPort)",
        [int]$TimeoutSec = 60
    )
    $pattern = "port-forward.*svc/$([regex]::Escape($Service))\s"
    Get-CimInstance Win32_Process -Filter "Name='kubectl.exe'" |
        Where-Object { $_.CommandLine -match $pattern } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
    Start-Sleep -Milliseconds 500
    if (Test-LocalPort $LocalPort) {
        throw "Port $LocalPort is already used by another program. Re-run with a different port."
    }

    Invoke-Step $Title `
        "Start-Process kubectl -ArgumentList 'port-forward svc/$Service -n $Namespace $($LocalPort):$($RemotePort)' -WindowStyle Hidden"
    Wait-Until { Test-LocalPort $LocalPort } "localhost:$LocalPort" $TimeoutSec
}

# Returns the Git remote "origin" as an HTTPS URL that Argo CD can clone.
# Converts SSH form (git@<host-alias>:owner/repo.git) because Argo CD cannot
# resolve a local SSH host alias such as "github-guan".
function Get-RepoHttpsUrl {
    $repo = git remote get-url origin
    if ($repo -match '^git@[^:]+:(.+)$') { $repo = "https://github.com/$($Matches[1])" }
    return $repo
}

# Returns $true if something is listening on localhost:$Port (fast, no ping like Test-NetConnection).
function Test-LocalPort([int]$Port) {
    $client = New-Object Net.Sockets.TcpClient
    try { $client.Connect("127.0.0.1", $Port); $true } catch { $false } finally { $client.Dispose() }
}
