# Shared helpers for all task scripts.
# Load it at the top of a script with:   . "$PSScriptRoot\..\common.ps1"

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

# Returns $true if something is listening on localhost:$Port (fast, no ping like Test-NetConnection).
function Test-LocalPort([int]$Port) {
    $client = New-Object Net.Sockets.TcpClient
    try { $client.Connect("127.0.0.1", $Port); $true } catch { $false } finally { $client.Dispose() }
}
