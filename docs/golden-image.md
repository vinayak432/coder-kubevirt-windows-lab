# Building the Windows golden image (one time, manual)

Goal: a sysprepped Windows Server 2022 disk stored as PVC `win2022-golden` in `coder-workspaces`.
Every workspace clones it (CDI host-assisted clone on EBS: slow for 80 GiB, but works).

## 1. Install
```bash
ISO_URL=<your licensed/evaluation Windows Server 2022 ISO URL> scripts/04-golden-builder.sh
virtctl start win-golden-builder -n coder-workspaces
virtctl vnc   win-golden-builder -n coder-workspaces     # needs a local VNC viewer
```
Install "Windows Server 2022 Standard (Desktop Experience)" onto the 80 GiB disk (SATA, so no driver step is needed).
Run Windows Update. Install what every developer needs (Git, VS Code, ...).

## 2. Optional: virtio drivers
The builder has the virtio driver CD attached. Install `virtio-win-gt-x64.msi` for guest tools.
Only after a *tested* boot with a temporary extra virtio disk attached should you switch the template to
`disk_bus = "virtio"` and `nic_model = "virtio"`. Until then keep sata/e1000e (slower, but they always boot).

## 3. Bake in RDP + boot task
Copy `golden-image/coder-boot.ps1` and `golden-image/prepare-golden.ps1` into the VM (paste via the console
or download from your repo), then run `prepare-golden.ps1` as Administrator.

## 4. Sysprep and freeze
Edit the password in `golden-image/unattend.xml`, copy it to `C:\golden\unattend.xml`, then:
```powershell
C:\Windows\System32\Sysprep\sysprep.exe /generalize /oobe /shutdown /unattend:C:\golden\unattend.xml
```
When the VM is off:
```bash
kubectl -n coder-workspaces delete vm win-golden-builder     # keeps the PVCs
kubectl -n coder-workspaces delete dv win2022-iso            # optional: free 8 GiB
```
`win2022-golden` is now the template disk. Never boot it again: clone it instead.
Sysprep limits: re-running it on the same install is capped by Windows; rebuild from the ISO for a new image.

## 5. Checkpoint before using Coder
Clone to a scratch VM (copy the `win-...` DataVolumeTemplate idea from the template, or let a first Coder
workspace be the test). Look in the guest at `C:\coder\boot.log`: it must show the bootstrap disk found,
rename + reboot once, then `starting coder agent`.
