[CmdletBinding()]
param(
    [string]$User = "stephen",
    [string[]]$Devices = @(),
    [string]$AssetDir = "F:\work-2026-b\2026-11-30-antigravity-gpt-arm64",
    [switch]$WithMihomo
)

$ErrorActionPreference = "Stop"

function Require-Command([string]$Name) {
    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        throw "Required command not found: $Name. Install Windows OpenSSH Client first."
    }
}

Require-Command "ssh"
Require-Command "scp"

if (-not (Test-Path -LiteralPath $AssetDir -PathType Container)) {
    throw "Asset directory does not exist: $AssetDir"
}

$assetNames = @(
    "Antigravity.tar.gz",
    "awesun_16.8.0.34767_arm64.deb",
    "chatgpt_arm64.deb",
    "code_1.148.0-1795525917_arm64.deb",
    "jingpad-mihomo-manager-install.sh",
    "node-v22.23.5-linux-arm64.tar.xz"
)

$assetPaths = @()
foreach ($name in $assetNames) {
    $path = Join-Path $AssetDir $name
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Required installer asset missing: $path"
    }
    $assetPaths += $path
}

$installerPath = Join-Path $PSScriptRoot "install-jingpad.sh"
if (-not (Test-Path -LiteralPath $installerPath -PathType Leaf)) {
    throw "install-jingpad.sh not found beside this PowerShell script: $installerPath"
}

if ($Devices.Count -eq 0) {
    $d1 = Read-Host "Enter JingPad #1 IP address or hostname"
    $d2 = Read-Host "Enter JingPad #2 IP address or hostname"
    if ([string]::IsNullOrWhiteSpace($d1) -or [string]::IsNullOrWhiteSpace($d2)) {
        throw "Both device addresses are required."
    }
    $Devices = @($d1, $d2)
}

Write-Host ""
Write-Host "Targets: $($Devices -join ', ')" -ForegroundColor Cyan
Write-Host "User: $User"
Write-Host "Assets: $AssetDir"
Write-Host "Mihomo manager requested: $([bool]$WithMihomo)"
Write-Host ""
Write-Host "The script uses SSH/SCP interactively. You may be asked for the JingPad password and sudo password." -ForegroundColor Yellow

foreach ($device in $Devices) {
    $remote = "$User@$device"
    $remoteDir = "~/Applications/installers/"

    Write-Host ""
    Write-Host "========== Deploying to $remote ==========" -ForegroundColor Cyan

    & ssh $remote "mkdir -p ~/Applications/installers"
    if ($LASTEXITCODE -ne 0) {
        throw "Could not create installer directory on $remote"
    }

    $scpArgs = @()
    $scpArgs += $assetPaths
    $scpArgs += "${remote}:$remoteDir"
    & scp @scpArgs
    if ($LASTEXITCODE -ne 0) {
        throw "SCP asset transfer failed for $remote"
    }

    & scp $installerPath "${remote}:~/Applications/installers/install-jingpad.sh"
    if ($LASTEXITCODE -ne 0) {
        throw "SCP install-jingpad.sh failed for $remote"
    }

    $remoteCommand = "chmod +x ~/Applications/installers/install-jingpad.sh && bash ~/Applications/installers/install-jingpad.sh"
    if ($WithMihomo) {
        $remoteCommand += " --with-mihomo"
    }

    Write-Host "Starting installation on $remote ..." -ForegroundColor Green
    & ssh -t $remote $remoteCommand
    if ($LASTEXITCODE -ne 0) {
        throw "Remote installation returned non-zero on $remote. Check ~/Applications/installers/logs/ on that device."
    }

    Write-Host "Completed $remote" -ForegroundColor Green
}

Write-Host ""
Write-Host "All selected JingPads have completed the deployment script." -ForegroundColor Green
Write-Host "Please perform GUI launch, Sunlogin incoming-control and reboot checks on each device."