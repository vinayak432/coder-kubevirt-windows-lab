# Windows Workspace RDP Access

This guide explains how to connect to Windows Server 2022 GUI workspaces running as KubeVirt virtual machines in the `coder-workspaces` namespace.

## 1. Connection methods

There are two connection methods in this lab:

| Method | Status | Description |
|---|---|---|
| Direct VM RDP using virtctl | Tested | Port-forward directly to the KubeVirt VM |
| Coder-mediated RDP | Pending validation | Connect through the Coder workspace and its agent |

## 2. Direct VM RDP using virtctl

This method provides direct access to a running Windows VM through a local port-forward.

### Step 1: Identify the VM

```powershell
kubectl get vms -n coder-workspaces
kubectl get vmis -n coder-workspaces
```

Identify the VM name and confirm that its VirtualMachineInstance is Running.

### Step 2: Start the RDP port-forward

Replace `<vm-name>` with the actual VM name:

```powershell
virtctl port-forward vm/<vm-name> -n coder-workspaces 13391:3389
```

Keep this terminal open while using RDP.

### Step 3: Open Remote Desktop

In another PowerShell window, run:

```powershell
mstsc /v:localhost:13391
```

Sign in using the Windows account configured inside that VM.

Direct VM RDP access has been tested successfully in the current lab.

## 3. Coder-mediated RDP

The intended user workflow is:

1. Sign in to the Coder platform.
2. Open the assigned Windows workspace.
3. Wait for the Coder agent to report Connected.
4. Use the workspace's configured RDP application or port-forward instructions.
5. Authenticate using the workspace Windows account.

The intended CLI port-forward command is:

```powershell
coder port-forward <workspace-name> --tcp 3399:3389
```

Then connect using:

```powershell
mstsc /v:localhost:3399
```

**Validation status:** The complete Coder-mediated RDP workflow has not yet been confirmed. The Coder agent connection and workspace lifecycle still require validation.

## 4. Windows RDP prerequisites

Inside the Windows guest, verify:

- Remote Desktop is enabled.
- Remote Desktop Services (`TermService`) is running.
- Windows Firewall allows Remote Desktop.
- The workspace account has permission to log in through Remote Desktop.
- The VM is running and reachable.
- The Windows guest has completed its initial boot and configuration.

The repository includes:

`windows-setup/enable-rdp.ps1`

Run it from an elevated PowerShell session inside Windows if RDP needs to be enabled.

## 5. Troubleshooting

### RDP connection refused

Check that the VM is running:

```powershell
kubectl get vmis -n coder-workspaces
```

Check that the port-forward command is still running.

### RDP connection times out

Check the VM and its network configuration:

```powershell
kubectl describe vmi <vm-name> -n coder-workspaces
```

Verify that Windows has booted and that `TermService` is running.

### Black or blank screen

The image preparation script configures Remote Desktop with Network Level Authentication enabled and disables UDP transport. Verify that these settings remain in place inside the Windows guest.

### Coder workspace is running but agent is disconnected

Check the Windows guest logs:

- `C:\coder\boot.log`
- `C:\coder\agent.log`

Also verify that the Coder agent initialization script has executed successfully.

## 6. Security notes

- Do not expose Windows RDP directly to the public internet.
- Prefer authenticated access through Coder or a controlled port-forward.
- Use unique workspace credentials.
- Do not store real passwords or agent tokens in Git.
- Protect local administrator credentials and bootstrap configuration.
- Close port-forward sessions when they are no longer needed.
