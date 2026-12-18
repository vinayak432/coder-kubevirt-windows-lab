# Windows Server 2022 GUI Golden Image

This guide documents the Windows Server 2022 Desktop Experience image used by the Coder + KubeVirt Windows workspace lab.

> **Current status:** Windows Server 2022 Desktop Experience has been installed and updated on the V2 builder disk. Final Sysprep/generalization and golden-image validation are still pending. Do not use this disk as a production-ready golden image until those steps are completed and tested.

## 1. Current lab resources

| Resource | Name | Details |
|---|---|---|
| Namespace | `coder-workspaces` | Windows VM resources |
| Builder VM | `win-gui-builder-v2` | 4 vCPU, 8 GiB RAM |
| GUI disk DataVolume | `win2022-gui-golden-v2` | Existing 91 GiB disk |
| Windows ISO PVC | `win2022-iso` | Windows Server 2022 installation media |
| StorageClass | `gp3` | EBS-backed storage |
| Node selection | `workload=kvm` | KVM-capable worker node |

The existing GUI disk is 91 GiB. The repository's `gui-disk.yaml` requests 91 GiB for a newly created blank disk in a fresh lab. Do not apply that manifest to the existing disk.

## 2. Repository files

| File | Purpose |
|---|---|
| `k8s/golden/gui-disk.yaml` | Defines a blank GUI disk DataVolume |
| `k8s/golden/gui-builder.yaml` | Defines the GUI builder VirtualMachine |
| `scripts/06-create-gui-builder.ps1` | Creates and checks a new GUI builder disk |
| `golden-image/coder-boot.ps1` | Configures the Windows workspace at boot |
| `golden-image/prepare-golden.ps1` | Prepares the Windows image with the Coder boot task |
| `golden-image/unattend.xml` | Sysprep unattended setup template |
| `windows-setup/enable-rdp.ps1` | Enables Windows Remote Desktop |

## 3. Windows installation

The V2 builder uses:

- Windows Server 2022 Desktop Experience.
- SATA disk interface.
- E1000E network interface.
- Four virtual CPUs.
- Eight GiB memory.
- A persistent EBS-backed disk.

Windows installation and updates have been completed on the existing V2 image.

For a new lab, first review the Kubernetes manifests and confirm that the intended namespace, disk names, storage class and ISO PVC are correct.

Do not execute the provisioning script against the existing lab without checking whether the DataVolume already exists.

## 4. Install Windows updates and developer tools

Inside the Windows builder VM:

1. Complete Windows installation.
2. Install Windows updates.
3. Reboot and verify that updates have completed.
4. Install required developer tools, such as Git and Git Bash.
5. Verify that required executables are available in the Windows PATH.
6. Confirm that Windows starts successfully after a reboot.

The current lab has Git and Git Bash installed. Additional tools should be documented when they are verified.

## 5. Configure Remote Desktop

Run PowerShell as Administrator inside Windows.

The repository includes:

`windows-setup/enable-rdp.ps1`

This script:

- Enables Remote Desktop connections.
- Enables the Windows Remote Desktop firewall rules.
- Sets Remote Desktop Services to Automatic.
- Starts the Remote Desktop service.

Keep Network Level Authentication enabled unless a documented compatibility requirement requires otherwise.

The current lab has successfully tested direct RDP access to a Windows VM.

See [RDP Access Guide](rdp-access.md).

## 6. Prepare the Coder boot script

The golden image uses:

`golden-image/coder-boot.ps1`

The intended boot workflow is:

1. Wait for the Coder bootstrap virtual CD.
2. Read the workspace-specific configuration.
3. Expand the Windows C: partition if required.
4. Set the unique computer name.
5. Create or update the developer account.
6. Grant the developer local Administrator privileges.
7. Enable RDP and start the RDP service.
8. Start the Coder agent initialization script.

The scheduled task is configured by:

`golden-image/prepare-golden.ps1`

Run preparation only after reviewing the scripts and confirming the expected behavior inside the builder VM.

### Security considerations

- The bootstrap Secret contains the Coder agent token and the workspace developer password.
- The boot script reads these values inside Windows.
- Workspace users currently receive local Administrator privileges.
- Local administrators may be able to access bootstrap material available inside the guest.
- Protect the VM, credentials and bootstrap data accordingly.
- Rotate credentials that have been exposed during development.

The current agent startup and reconnection behavior still require validation.

## 7. Sysprep and image generalization

The repository includes:

`golden-image/unattend.xml`

This is a template, not a file containing a production password.

Before Sysprep:

1. Review the unattended configuration.
2. Replace the placeholder Administrator password locally with a unique temporary password.
3. Never commit a real password into Git.
4. Verify that the Windows boot configuration and scheduled task are correct.
5. Back up the existing disk before attempting generalization.
6. Confirm that the image can be rebuilt if Sysprep fails.

The intended Sysprep command is:

```powershell
C:\Windows\System32\Sysprep\sysprep.exe /generalize /oobe /shutdown /unattend:C:\golden\unattend.xml
```

**Do not run this command on the current V2 image until the preparation process has been reviewed and the existing disk has been safely backed up.**

After Sysprep, the VM should shut down. The generalized source disk must not be booted again before cloning it for workspaces.

Sysprep has limitations on repeated generalization. If the installation reaches its generalization limit or becomes unusable, rebuild from installation media rather than repeatedly attempting Sysprep.

## 8. Golden image validation

Before connecting the image to Coder, validate the following in a separate test VM created from a clone:

- Windows boots successfully.
- Windows completes its initial setup.
- The developer account is created correctly.
- The computer name is unique.
- RDP is enabled and accessible.
- The Windows partition uses the expected disk capacity.
- The Coder bootstrap CD is detected.
- The boot script completes the account and RDP configuration.
- The Coder agent connects successfully.
- The agent reconnects after a Windows reboot.
- Workspace stop and start behavior is reliable.

Do not declare the golden image production-ready until these tests pass.

## 9. Preserve existing resources

The current lab contains persistent Windows storage that must be preserved.

Do not casually delete:

- `win2022-gui-golden-v2`
- `win2022-iso`
- `win2022-gui-golden`
- `win2022-golden`

The older disks may be useful for comparison or recovery.

The repository cleanup script can delete all DataVolumes and PVCs in the workspace namespace. It must not be used as a routine image cleanup operation.

## 10. Current validation status

| Item | Status |
|---|---|
| Windows Server 2022 GUI installation | Completed |
| Windows updates | Completed |
| Git and Git Bash installation | Completed |
| RDP configuration | Manually tested |
| V2 GUI disk | Existing 91 GiB disk |
| Boot task preparation | Requires final validation |
| Sysprep/generalization | Pending |
| Golden image clone test | Pending final validation |
| Coder agent connection | Pending |
| Full Coder workspace lifecycle | Pending |

The V2 disk is currently an installed Windows GUI build, not yet a fully validated generalized golden image.
