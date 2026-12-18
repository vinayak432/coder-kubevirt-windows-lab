$ErrorActionPreference = "Stop"

$RepoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $RepoRoot

function Invoke-Kubectl {
    param([string[]]$KubectlArgs)

    $result = & kubectl @KubectlArgs

    if ($LASTEXITCODE -ne 0) {
        throw "kubectl command failed: kubectl $($KubectlArgs -join ' ')"
    }

    return $result
}

$Namespace = "coder-workspaces"
$DiskName = "win2022-gui-golden-v2"
$IsoName = "win2022-iso"

Write-Host ""
Write-Host "Windows GUI builder disk creation"
Write-Host "----------------------------------"

Write-Host "`nActive Kubernetes context:"
Invoke-Kubectl -KubectlArgs @("config", "current-context")

Write-Host "`nChecking namespace..."
$namespaceResult = Invoke-Kubectl -KubectlArgs @(
    "get", "namespace", $Namespace, "-o", "name"
)

if (-not $namespaceResult) {
    throw "Namespace $Namespace was not found."
}

Write-Host "Namespace exists."

Write-Host "`nChecking existing DataVolume..."
$existingDV = Invoke-Kubectl -KubectlArgs @(
    "get", "dv", $DiskName,
    "-n", $Namespace,
    "--ignore-not-found", "-o", "name"
)

if ($existingDV) {
    throw "STOP: DataVolume $DiskName already exists. Existing disk will not be modified."
}

Write-Host "`nChecking existing PVC..."
$existingPVC = Invoke-Kubectl -KubectlArgs @(
    "get", "pvc", $DiskName,
    "-n", $Namespace,
    "--ignore-not-found", "-o", "name"
)

if ($existingPVC) {
    throw "STOP: PVC $DiskName already exists. Existing storage will not be modified."
}

Write-Host "`nChecking Windows ISO PVC..."
$isoStatus = Invoke-Kubectl -KubectlArgs @(
    "get", "pvc", $IsoName,
    "-n", $Namespace,
    "-o", "jsonpath={.status.phase}"
)

if ($isoStatus -ne "Bound") {
    throw "Windows ISO PVC is not Bound. Current status: $isoStatus"
}

Write-Host "Windows ISO PVC is Bound."

Write-Host "`nThe following new resource will be created:"
Write-Host "  DataVolume: $DiskName"
Write-Host "  Namespace:  $Namespace"
Write-Host "  Manifest:   k8s/golden/gui-disk.yaml"
Write-Host "  Disk size:  91 GiB (blank disk)"

Write-Host "`nWARNING: This script is intended for a fresh lab disk."
$confirmation = Read-Host "Type CREATE-GUI-DISK to continue"

if ($confirmation -cne "CREATE-GUI-DISK") {
    Write-Host "Cancelled. No resources were created."
    exit 0
}

Write-Host "`nCreating blank GUI disk..."
Invoke-Kubectl -KubectlArgs @(
    "apply", "-f", ".\k8s\golden\gui-disk.yaml"
)

if ($LASTEXITCODE -ne 0) {
    throw "DataVolume creation failed."
}

Write-Host "`nWaiting for DataVolume readiness..."
Invoke-Kubectl -KubectlArgs @(
    "wait", "-n", $Namespace,
    "--for=condition=Ready",
    "dv/$DiskName",
    "--timeout=10m"
)

Write-Host "`nVerifying disk..."
Invoke-Kubectl -KubectlArgs @(
    "get", "dv", $DiskName, "-n", $Namespace
)

Invoke-Kubectl -KubectlArgs @(
    "get", "pvc", $DiskName, "-n", $Namespace
)

Write-Host "`nBlank GUI disk is ready."
Write-Host "The builder VM has NOT been started by this script."
