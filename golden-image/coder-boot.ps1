# C:\coder\coder-boot.ps1  -- runs as SYSTEM at every boot (scheduled task "CoderBoot").
# Reads the bootstrap CD (label CODERBOOT) that the Coder template mounts and starts the Coder agent.
$ErrorActionPreference = 'Stop'
$log = 'C:\coder\boot.log'
function Log($m) { Add-Content -Path $log -Value ("{0} {1}" -f (Get-Date -Format s), $m) }
New-Item -ItemType Directory -Force -Path C:\coder | Out-Null
Log 'boot script start'

# 1. Find the bootstrap disk (retry: the CD can appear a few seconds after boot).
$cfg = $null
for ($i = 0; $i -lt 120 -and -not $cfg; $i++) {
  foreach ($d in (Get-PSDrive -PSProvider FileSystem)) {
    if (Test-Path (Join-Path $d.Root 'coder_agent_token')) { $cfg = $d.Root; break }
  }
  if (-not $cfg) { Start-Sleep -Seconds 5 }
}
if (-not $cfg) { Log 'bootstrap disk not found'; exit 1 }
Log "bootstrap disk at $cfg"

function Read-Key($name) { (Get-Content -Raw -Path (Join-Path $cfg $name)).Trim() }
$token    = Read-Key 'coder_agent_token'
$user     = Read-Key 'guest_username'
$pass     = Read-Key 'guest_password'
$hostname = Read-Key 'guest_hostname'
$isAdmin  = (Read-Key 'guest_is_admin') -eq 'true'
Copy-Item -Force (Join-Path $cfg 'coder_init_script') 'C:\coder\agent-init.ps1'

# 2. Grow C: to the disk size chosen in the template (clone may be larger than the golden disk).
try {
  $max = (Get-PartitionSupportedSize -DriveLetter C).SizeMax
  if ((Get-Partition -DriveLetter C).Size -lt $max) { Resize-Partition -DriveLetter C -Size $max; Log 'resized C:' }
} catch { Log "resize skipped: $_" }

# 3. Per-VM identity: computer name (needs one reboot).
if ($env:COMPUTERNAME -ne $hostname.ToUpper()) {
  Log "renaming $env:COMPUTERNAME -> $hostname and rebooting"
  Rename-Computer -NewName $hostname -Force
  Restart-Computer -Force
  exit 0
}

# 4. Developer account with a per-workspace password.
$sec = ConvertTo-SecureString $pass -AsPlainText -Force
if (Get-LocalUser -Name $user -ErrorAction SilentlyContinue) { Set-LocalUser -Name $user -Password $sec }
else { New-LocalUser -Name $user -Password $sec -PasswordNeverExpires -AccountNeverExpires | Out-Null }
Add-LocalGroupMember -Group 'Remote Desktop Users' -Member $user -ErrorAction SilentlyContinue
if ($isAdmin) { Add-LocalGroupMember -Group 'Administrators' -Member $user -ErrorAction SilentlyContinue }
else { Remove-LocalGroupMember -Group 'Administrators' -Member $user -ErrorAction SilentlyContinue }
# Break-glass built-in Administrator stays disabled.
Disable-LocalUser -Name 'Administrator' -ErrorAction SilentlyContinue

# 5. RDP (idempotent; also baked into the image).
Set-ItemProperty -Path 'HKLM:\System\CurrentControlSet\Control\Terminal Server' -Name fDenyTSConnections -Value 0
Enable-NetFirewallRule -DisplayGroup 'Remote Desktop' -ErrorAction SilentlyContinue
Set-Service TermService -StartupType Automatic; Start-Service TermService

# 6. Start the Coder agent. The init script reads the token from the environment.
# Verify against your Coder version: the Windows init_script must run as a long-lived process.
$env:CODER_AGENT_TOKEN = $token
Log 'starting coder agent'
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File 'C:\coder\agent-init.ps1' *>> 'C:\coder\agent.log'
Log "agent exited with code $LASTEXITCODE"
exit 1   # non-zero so the task's restart-on-failure policy relaunches it
