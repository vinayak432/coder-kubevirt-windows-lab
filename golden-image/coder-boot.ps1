
# C:\coder\coder-boot.ps1
# Runs as SYSTEM through the CoderBoot scheduled task.

$ErrorActionPreference = 'Stop'
$log = 'C:\coder\boot.log'

New-Item -ItemType Directory -Force -Path 'C:\coder' | Out-Null

function Log($message) {
    Add-Content -Path $log -Value ("{0} {1}" -f (Get-Date -Format s), $message)
}

Log 'Coder boot script started'

# 1. Find the Coder bootstrap CD.
$cfg = $null

for ($i = 0; $i -lt 120 -and -not $cfg; $i++) {
    foreach ($drive in (Get-PSDrive -PSProvider FileSystem)) {
        if (Test-Path (Join-Path $drive.Root 'coder_agent_token')) {
            $cfg = $drive.Root
            break
        }
    }

    if (-not $cfg) {
        Start-Sleep -Seconds 5
    }
}

if (-not $cfg) {
    Log 'ERROR: Bootstrap disk not found'
    exit 1
}

Log "Bootstrap disk found at $cfg"

function Read-Key($name) {
    (Get-Content -Raw -Path (Join-Path $cfg $name)).Trim()
}

$token    = Read-Key 'coder_agent_token'
$user     = Read-Key 'guest_username'
$pass     = Read-Key 'guest_password'
$hostname = Read-Key 'guest_hostname'

Copy-Item -Force (Join-Path $cfg 'coder_init_script') 'C:\coder\agent-init.ps1'

# 2. Expand the Windows partition to use the available disk capacity.
try {
    $max = (Get-PartitionSupportedSize -DriveLetter C).SizeMax
    $current = (Get-Partition -DriveLetter C).Size

    if ($current -lt $max) {
        Resize-Partition -DriveLetter C -Size $max
        Log 'C: partition expanded'
    }
}
catch {
    Log "Partition expansion skipped: $_"
}

# 3. Set a unique computer name for this workspace.
if ($env:COMPUTERNAME -ne $hostname.ToUpper()) {
    Log "Renaming computer to $hostname"
    Rename-Computer -NewName $hostname -Force
    Restart-Computer -Force
    exit 0
}

# 4. Create or update the developer account.
$securePassword = ConvertTo-SecureString $pass -AsPlainText -Force

$existingUser = Get-LocalUser -Name $user -ErrorAction SilentlyContinue

if ($existingUser) {
    Set-LocalUser -Name $user -Password $securePassword
}
else {
    New-LocalUser -Name $user `
        -Password $securePassword `
        -PasswordNeverExpires `
        -AccountNeverExpires | Out-Null
}

# Always grant the workspace user local administrator rights.
Add-LocalGroupMember -Group 'Administrators' -Member $user -ErrorAction SilentlyContinue

# Allow Remote Desktop access.
Add-LocalGroupMember -Group 'Remote Desktop Users' -Member $user -ErrorAction SilentlyContinue

# Disable the built-in Administrator account.
Disable-LocalUser -Name 'Administrator' -ErrorAction SilentlyContinue

Log "Developer account configured: $user (local administrator)"

# 5. Enable Remote Desktop.
Set-ItemProperty `
    -Path 'HKLM:\System\CurrentControlSet\Control\Terminal Server' `
    -Name 'fDenyTSConnections' `
    -Value 0

Enable-NetFirewallRule -DisplayGroup 'Remote Desktop' -ErrorAction SilentlyContinue

Set-Service TermService -StartupType Automatic
Start-Service TermService

# 6. Start the Coder agent.
$env:CODER_AGENT_TOKEN = $token

Log 'Starting Coder agent'

& powershell.exe -NoProfile -ExecutionPolicy Bypass `
    -File 'C:\coder\agent-init.ps1' *>> 'C:\coder\agent.log'

Log "Coder agent exited with code $LASTEXITCODE"

exit 1
