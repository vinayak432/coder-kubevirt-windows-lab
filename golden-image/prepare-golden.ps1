# Run ONCE inside the Windows builder VM as Administrator, after Windows is installed and updated.
# Bakes RDP + the boot task into the image. Does NOT contain any secrets.
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force -Path C:\coder | Out-Null
Copy-Item -Force "$PSScriptRoot\coder-boot.ps1" C:\coder\coder-boot.ps1

# Lock the folder to SYSTEM + Administrators (agent token lands on disk here at runtime).
icacls C:\coder /inheritance:r /grant 'SYSTEM:(OI)(CI)F' 'Administrators:(OI)(CI)F' | Out-Null

# RDP on, NLA kept ON, UDP transport off (Windows Server 2022 over Coder's tunnel can show a blank screen).
Set-ItemProperty -Path 'HKLM:\System\CurrentControlSet\Control\Terminal Server' -Name fDenyTSConnections -Value 0
Set-ItemProperty -Path 'HKLM:\System\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp' -Name UserAuthentication -Value 1
Enable-NetFirewallRule -DisplayGroup 'Remote Desktop'
New-Item -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\Terminal Services' -Force | Out-Null
New-ItemProperty -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\Terminal Services' -Name 'SelectTransport' -Value 1 -PropertyType DWORD -Force | Out-Null

# Boot task: SYSTEM, at startup, restart on failure (keeps the agent alive).
$action   = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument '-NoProfile -ExecutionPolicy Bypass -File C:\coder\coder-boot.ps1'
$trigger  = New-ScheduledTaskTrigger -AtStartup
$settings = New-ScheduledTaskSettingsSet -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1) -ExecutionTimeLimit ([TimeSpan]::Zero) -StartWhenAvailable
Register-ScheduledTask -TaskName 'CoderBoot' -Action $action -Trigger $trigger -Settings $settings -User 'SYSTEM' -RunLevel Highest -Force | Out-Null

Write-Host 'Golden image prepared. Next: edit unattend.xml password, then run sysprep (see docs/golden-image.md).'
