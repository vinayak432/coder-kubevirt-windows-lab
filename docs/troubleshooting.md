# Troubleshooting Guide

This guide covers common issues encountered in the Coder + KubeVirt Windows GUI workspace lab on AWS EKS.

## 1. KVM and worker node issues

### `/dev/kvm` is missing

KubeVirt requires hardware virtualization support on the worker node.

Check the node:

```bash
kubectl get nodes -o wide
```

Check the KVM workload label:

```bash
kubectl get nodes -l workload=kvm
```

Verify `/dev/kvm` from a suitable diagnostic pod or on the worker node.

Do not schedule Windows VMs on a node that does not expose the required KVM device.

### Windows VM remains in Scheduling state

Inspect the VM and VirtualMachineInstance:

```bash
kubectl get vm,vmi -n coder-workspaces
kubectl describe vmi <vm-name> -n coder-workspaces
```

Common causes include:

- Insufficient CPU or memory on the KVM worker.
- Node selector does not match an available node.
- Persistent disk is not accessible from the selected node.
- PVC is not Bound.
- Scheduling constraints or node taints.

Check node capacity and pod events before changing resources.

## 2. DataVolume and storage issues

### DataVolume clone does not complete

Check DataVolumes:

```bash
kubectl get dv -n coder-workspaces
kubectl describe dv <datavolume-name> -n coder-workspaces
```

Check PVCs:

```bash
kubectl get pvc -n coder-workspaces
```

Confirm:

- The source golden PVC exists.
- The source disk is available for cloning.
- The destination PVC has sufficient capacity.
- The storage class is correct.
- The required CDI permissions and components are available.

The current GUI golden disk is named `win2022-gui-golden-v2`.

Do not assume that older disk names such as `win2022-golden` refer to the current GUI image.

### PVC remains Pending

Inspect the PVC:

```bash
kubectl describe pvc <pvc-name> -n coder-workspaces
```

Check the StorageClass:

```bash
kubectl get storageclass
```

The current lab uses the `gp3` StorageClass backed by AWS EBS.

EBS volume topology and availability zone constraints can affect VM scheduling.

## 3. Windows guest boot issues

### Windows VM does not boot

Inspect the VM and VMI:

```bash
kubectl describe vm <vm-name> -n coder-workspaces
kubectl describe vmi <vm-name> -n coder-workspaces
```

Use the KubeVirt console to inspect Windows startup.

Check that:

- The root disk is attached.
- The disk boot order is correct.
- The disk bus is compatible with the installed Windows drivers.
- The VM has sufficient CPU and memory.
- The Windows installation has completed successfully.

The current builder configuration uses SATA disks and an E1000E network interface.

### Windows boot task does not execute

The image preparation script creates a scheduled task named `CoderBoot`.

Inside Windows, inspect it:

```powershell
Get-ScheduledTask -TaskName CoderBoot
Get-ScheduledTaskInfo -TaskName CoderBoot
```

Check the boot log:

```powershell
Get-Content C:\coder\boot.log -Tail 50
```

Verify that:

- The task is configured to run as SYSTEM.
- The task trigger is AtStartup.
- The script exists at `C:\coder\coder-boot.ps1`.
- The bootstrap CD is attached and readable.
- The task is configured to restart after failure.

The current boot script exits with a non-zero status if the Coder agent process exits. This is intended to trigger the scheduled task restart policy and must be validated during testing.

### Bootstrap disk is not detected

Inspect the boot log:

```powershell
Get-Content C:\coder\boot.log -Tail 50
```

The script searches available filesystem drives for `coder_agent_token`.

Confirm that the bootstrap virtual CD is attached and that the expected configuration files are readable.

### Developer account is not created

Inspect the boot log and confirm that the script successfully reads:

- `guest_username`
- `guest_password`
- `guest_hostname`

Check local users:

```powershell
Get-LocalUser
```

Check local Administrators membership:

```powershell
Get-LocalGroupMember Administrators
```

The current project configuration intentionally grants workspace users local Administrator privileges.

## 4. Coder agent issues

### Coder agent does not connect

Inside Windows, inspect:

```powershell
Get-Content C:\coder\agent.log -Tail 100
Get-Content C:\coder\boot.log -Tail 100
```

Verify:

- The Coder agent initialization script exists.
- The bootstrap token is available.
- Windows DNS and outbound network connectivity work.
- The configured Coder access URL is reachable from the guest.
- The Coder server is healthy.

The guest must be able to reach the configured Coder endpoint.

Do not assume that a Kubernetes-internal service address is reachable from the Windows guest.

### Agent disconnects after Windows reboot

Check the `CoderBoot` scheduled task:

```powershell
Get-ScheduledTaskInfo -TaskName CoderBoot
```

Inspect the boot and agent logs.

Confirm that the bootstrap disk is detected and that the agent initialization script starts again.

### Workspace is running but Coder reports Failed

Inspect both the Coder workspace status and Kubernetes resources:

```bash
kubectl get vm,vmi,dv,pvc -n coder-workspaces
```

A Windows VM may be running even when the Coder workspace provisioning operation reports an error.

Check the Coder workspace build logs and Terraform provider output before attempting another rebuild.

Avoid deleting a working VM or its PVC merely to clear a Coder status error.

## 5. RDP connectivity issues

### RDP connection is refused

Check that the VM is running:

```bash
kubectl get vmis -n coder-workspaces
```

Inside Windows, verify:

```powershell
Get-Service TermService
```

Confirm that Windows Firewall allows Remote Desktop.

### RDP connection times out

Check the VM status, network configuration and port-forward session.

For direct VM access, use:

```powershell
virtctl port-forward vm/<vm-name> -n coder-workspaces 13391:3389
```

Then connect from another terminal:

```powershell
mstsc /v:localhost:13391
```

Direct VM RDP access has been tested in this lab.

Coder-mediated RDP remains subject to Coder agent and workspace lifecycle validation.

### Black or blank RDP screen

Check the Remote Desktop configuration inside Windows.

The image preparation script keeps Network Level Authentication enabled and disables UDP transport to address potential blank-screen behavior over the port-forward.

## 6. Terraform provider issues

### Kubernetes manifest resource reports inconsistent result after apply

The lab has encountered this error with the Kubernetes Terraform provider:

```text
Provider produced inconsistent result after apply:
.object: wrong final value type: incorrect object attributes.
```

The error occurred during Coder workspace provisioning with `hashicorp/kubernetes` provider version `2.38.0`.

When this happens:

1. Capture the complete Terraform error.
2. Inspect the affected Kubernetes resource.
3. Check whether the VM, VMI, DataVolume and PVC were actually created.
4. Compare the live Kubernetes resource with the Terraform manifest.
5. Preserve any working VM and persistent disks.
6. Investigate provider compatibility and manifest schema handling before retrying.

Do not assume that a failed Terraform operation means all Kubernetes resources were removed.

Do not repeatedly rebuild the workspace without understanding the provider error.

## 7. Coder and Kubernetes RBAC issues

### Coder cannot create Kubernetes resources

Check the Coder service account and RBAC configuration:

```bash
kubectl get serviceaccounts -n coder
kubectl get roles,rolebindings -n coder-workspaces
kubectl get clusterroles,clusterrolebindings
```

Confirm that the service account used by the Coder Kubernetes provider has the required permissions for the workspace resources.

Review the workspace RBAC manifest before applying any permission changes.

## 8. Important resource protection

Before troubleshooting or rebuilding, inspect the existing resources:

```bash
kubectl get vm,vmi,dv,pvc -n coder-workspaces
```

The current lab contains persistent Windows disks and installation media.

Preserve these resources unless a specific, reviewed recovery or cleanup procedure requires otherwise:

- `win2022-gui-golden-v2`
- `win2022-gui-golden`
- `win2022-golden`
- `win2022-iso`

The repository cleanup script is destructive. Review `scripts/99-destroy.sh` before running it.

It can delete Windows VMs, DataVolumes, PVCs, Coder resources and Terraform-managed infrastructure.

Never use it as a routine troubleshooting command.
