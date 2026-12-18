# Coder + KubeVirt Windows GUI Workspaces on AWS EKS

A lab project for delivering Windows Server 2022 GUI developer workspaces using **Coder**, **KubeVirt**, **Containerized Data Importer (CDI)** and **Amazon Elastic Kubernetes Service (EKS)**.

Each developer workspace is designed to run in an isolated Windows virtual machine, backed by its own cloned persistent disk. Developers access the Windows desktop using Microsoft Remote Desktop (RDP).

> **Project status:** Core infrastructure and Windows GUI image installation have been completed in the Mumbai AWS region. Direct VM RDP connectivity has been tested. Final Sysprep preparation, Coder agent connectivity and reliable workspace lifecycle automation remain under validation. This repository is a lab implementation, not yet a production-ready deployment.

## Architecture

```text
Developer Laptop
      |
      | Microsoft Remote Desktop (RDP)
      |
      v
Coder Server
(AWS EKS)
      |
      | Coder workspace orchestration
      |
      v
Terraform + Kubernetes Provider
      |
      v
KubeVirt VirtualMachine
      |
      +---------------------------+
      |                           |
      v                           v
Windows Server 2022 GUI       Persistent Disk
Workspace VM                  Cloned Golden PVC
      |
      v
Windows RDP Service
      |
      v
Developer Desktop
```

### Infrastructure components

| Component | Responsibility |
|---|---|
| AWS EKS | Kubernetes control plane and worker infrastructure |
| KubeVirt | Runs Windows virtual machines inside Kubernetes |
| CDI | Imports and clones virtual machine disks |
| EBS CSI Driver | Provides persistent EBS-backed storage |
| Coder | Workspace provisioning and lifecycle management |
| Terraform | Defines Coder workspace infrastructure |
| Windows Server 2022 | GUI developer environment |
| Microsoft RDP | Remote desktop connectivity |

## Current lab environment

| Setting | Current configuration |
|---|---|
| AWS Region | Mumbai (`ap-south-1`) |
| EKS Cluster | `coder-win-lab` |
| Kubernetes | EKS-managed Kubernetes |
| KubeVirt | v1.10.0 |
| CDI | v1.67.0 |
| Coder | v2.40.1 |
| Coder CLI | v2.40.0 |
| Windows OS | Windows Server 2022 Desktop Experience |
| Golden disk | `win2022-gui-golden-v2` |
| Golden disk size | 91 GiB |
| ISO PVC | `win2022-iso` |
| Builder VM | `win-gui-builder-v2` |
| StorageClass | `gp3` |
| KVM node label | `workload=kvm` |

These values describe the lab environment used during development. They are not universal defaults for every deployment.

## Project structure

| Directory | Description |
|---|---|
| `terraform/` | AWS infrastructure provisioning |
| `scripts/` | Deployment, installation and verification scripts |
| `k8s/` | Kubernetes, KubeVirt, CDI and storage manifests |
| `coder-template/windows-kubevirt/` | Coder Terraform workspace template |
| `golden-image/` | Windows boot and image preparation scripts |
| `windows-setup/` | Windows configuration scripts |
| `docs/` | Architecture, image preparation, RDP and troubleshooting documentation |

## Windows golden image

The project uses a Windows Server 2022 GUI golden disk.

Current image resources:

- DataVolume: `win2022-gui-golden-v2`
- Persistent disk: 91 GiB
- Windows installation media PVC: `win2022-iso`
- Builder VM manifest: `k8s/golden/gui-builder.yaml`

The GUI operating system has been installed and updated. The final Sysprep/generalization process has not yet been completed and validated.

See [Golden Image Guide](docs/golden-image.md).

**Important:** Do not recreate, overwrite or delete the existing golden disk or Windows ISO when working with the current lab.

## Workspace provisioning workflow

The intended workspace workflow is:

1. Developer requests a Windows workspace in Coder.
2. Coder evaluates the Terraform workspace template.
3. Terraform creates the Kubernetes bootstrap Secret.
4. KubeVirt creates a Windows VirtualMachine.
5. CDI clones the configured golden PVC into a workspace-specific disk.
6. The Windows VM starts on a worker node labelled `workload=kvm`.
7. The Windows boot script configures the developer account and RDP.
8. The Coder agent connects to the Coder server.
9. The developer accesses the Windows desktop through RDP.

**Validation status:** The infrastructure and manual Windows VM/RDP path have been tested. The complete automated Coder agent and workspace lifecycle flow still requires validation.

## Deployment and setup

### Prerequisites

- AWS account with appropriate permissions.
- AWS CLI v2.
- kubectl.
- Terraform.
- Helm.
- Coder CLI.
- virtctl matching the installed KubeVirt version.
- Windows Server 2022 installation media.
- A supported EC2 instance configuration with nested virtualization.
- An EKS cluster with the required KubeVirt, CDI and storage components.

### Repository setup

```bash
git clone https://github.com/vinayak432/coder-kubevirt-windows-lab.git
cd coder-kubevirt-windows-lab
```

Review the example Terraform configuration:

```text
terraform/terraform.tfvars.example
```

Create your own local `terraform.tfvars` with environment-specific values. Do not commit credentials or real secret values.

### Fresh environment deployment

The repository contains scripts for provisioning a new lab:

| Script | Purpose |
|---|---|
| `scripts/00-check-prereqs.sh` | Checks prerequisites |
| `scripts/01-deploy-infra.sh` | Provisions AWS infrastructure |
| `scripts/02-install-virtualization.sh` | Installs KubeVirt components |
| `scripts/03-install-coder.sh` | Installs Coder |
| `scripts/04-golden-builder.sh` | Original golden-image builder workflow |
| `scripts/05-push-template.sh` | Pushes the Coder template |
| `scripts/06-create-gui-builder.ps1` | Creates the GUI builder disk |
| `scripts/verify-kvm.sh` | Checks KVM availability |

Review each script and its prerequisites before execution. Some scripts describe the original deployment workflow and may require adaptation for a fresh environment.

**Do not run the provisioning scripts against an existing cluster without reviewing their effects.**

## RDP connectivity

Two connection paths are relevant:

- **Direct VM access:** `virtctl port-forward` to the KubeVirt VM followed by Microsoft Remote Desktop. This path has been tested in the lab.
- **Coder-mediated access:** `coder port-forward` through the Windows Coder agent. This path is intended but is not yet fully validated because agent connectivity remains under investigation.

See [RDP Access Guide](docs/rdp-access.md).

## Known limitations and security considerations

- The Windows golden image has not completed final Sysprep validation.
- Coder agent startup and reconnection after Windows reboot require further testing.
- The Kubernetes Terraform provider has produced an inconsistent-result error involving `kubernetes_manifest` during workspace provisioning.
- Coder Desktop RDP URI behavior remains unverified.
- The bootstrap Secret contains the Coder agent token and Windows developer password.
- Workspace users currently receive local Administrator privileges. This is intentional for this lab but increases the impact of guest compromise.
- Use unique credentials and rotate any credentials exposed during development.
- Secure Coder access with HTTPS, appropriate authentication and network restrictions before wider use.
- Windows Server licensing and Remote Desktop Services licensing must be reviewed for the intended usage.
- Nested virtualization has performance and capacity implications.

See [Troubleshooting](docs/troubleshooting.md).

## Cost and cleanup warning

This environment can incur AWS charges from:

- EKS control plane.
- EC2 worker nodes.
- NAT Gateway and network traffic.
- EBS persistent volumes.
- Load balancers and related resources.

The repository includes `scripts/99-destroy.sh`.

> **WARNING:** This script is destructive. It deletes all VMs, DataVolumes and PVCs in the `coder-workspaces` namespace, uninstalls Coder and its database resources, and destroys Terraform-managed infrastructure. It can delete golden disks and Windows installation storage. Never run it against the current lab unless complete destruction is explicitly intended and all required data has been backed up.

## Documentation

- [Golden Image Guide](docs/golden-image.md)
- [RDP Access Guide](docs/rdp-access.md)
- [Troubleshooting Guide](docs/troubleshooting.md)

## Project objective

Demonstrate how Windows GUI developer environments can be provisioned as virtual machines on Kubernetes using KubeVirt, integrated with Coder for developer workspace management and backed by persistent cloud storage.

This project is intended for technical exploration, validation and further development toward a secure, repeatable platform engineering solution.
