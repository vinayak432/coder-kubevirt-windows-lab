# coder-kubevirt-windows-lab

Windows GUI developer workspaces on **Coder**, running as **KubeVirt VMs** on an **EKS** node group
with **nested virtualization** (regular, non-bare-metal EC2). Developers connect with **Microsoft RDP**
through Coder's port-forward (this replaces KasmVNC as the desktop path).

```
Laptop (mstsc -> localhost:3399)
  -> coder port-forward <ws> --tcp 3399:3389
  -> Coder server (pod on EKS system nodes)
  -> Coder agent INSIDE the Windows guest  (outbound connection, via NAT gateway)
  -> RDP 3389 inside the guest

Workspace create/start/stop/delete:
  Coder Terraform template -> kubernetes provider -> KubeVirt VirtualMachine
  -> VM pod on the KVM node (m8i, nested virtualization) -> own cloned EBS disk
```

## What you get
| Layer | Where |
|---|---|
| VPC, NAT, EKS, system + KVM node groups, EBS CSI | `terraform/` |
| StorageClass, KubeVirt, CDI, virtctl | `scripts/02-*`, `k8s/` |
| Postgres + Coder (Helm), RBAC for VM objects | `scripts/03-*`, `k8s/coder/` |
| Golden Windows image (manual build, scripted prep) | `docs/golden-image.md`, `golden-image/` |
| Coder template: 1 VM per workspace | `coder-template/windows-kubevirt/` |

## Run order (each step has a checkpoint - do not skip them)
1. `REGION=us-east-1 scripts/00-check-prereqs.sh` - tools, AWS login, nested-virt support for your instance type.
2. `scripts/01-deploy-infra.sh` - **Checkpoint:** `kubectl get nodes -L workload` shows 2 `system` + 1 `kvm` node.
3. `scripts/02-install-virtualization.sh`, then `scripts/verify-kvm.sh` - **Checkpoint:** `/dev/kvm PRESENT`.
   If it is missing, nested virtualization did not reach the node: stop and read `docs/troubleshooting.md`.
4. `scripts/03-install-coder.sh`, then `coder login <url>` to create the admin user.
5. Build the golden image (`ISO_URL=... scripts/04-golden-builder.sh`, then `docs/golden-image.md`).
   **Checkpoint:** a test VM cloned from `win2022-golden` boots to the login screen.
6. `scripts/05-push-template.sh`, create a workspace, connect over RDP (`docs/rdp-access.md`).
7. Tear down with `scripts/99-destroy.sh` (order matters, or EBS/NLB are orphaned and keep billing).

## Not verified - test these early (written from docs/knowledge, never run end to end)
- **Terraform:** `cpu_options { nested_virtualization }` in `aws_launch_template` needs a recent AWS provider. I could not run `terraform validate` where this was built. Run it first.
- **Secret as CD in a Windows guest:** `coder-boot.ps1` assumes KubeVirt exposes the Secret as a readable drive. Smoke-test with one VM before relying on it.
- **Windows Coder agent start:** the boot script sets `CODER_AGENT_TOKEN` and runs `coder_agent.init_script`. Confirm this matches your Coder version's Windows agent flow.
- **`kubernetes_manifest`** may complain about server-defaulted fields on the VirtualMachine. Fix with `computed_fields` if it does.
- **Coder Desktop RDP URI** in `coder_app.rdp`: verify the format in your version's docs; `coder port-forward` + `mstsc` always works.

## Real-world constraints
- **Licensing:** Windows Server in a KubeVirt guest on EC2, and RDS CALs for desktop use, are your responsibility. The Microsoft evaluation ISO is for the lab only (time-limited).
- **Performance:** nested virtualization adds overhead; fine for a demo, not native speed. AWS suggests bare metal for latency-sensitive work.
- **Capacity:** `m8i.2xlarge` = 8 vCPU/32 GiB, about two 8 GiB VMs. Use `m8i.4xlarge` (+ `kvm_core_count = 8`) for 3-4.
- **Security (lab level):** Coder is plain HTTP on a public NLB and the EKS API defaults to open. Restrict `api_allowed_cidrs`, then add a domain + ACM certificate before sharing.
- **Cost:** EKS control plane, one NAT gateway, 2 system nodes, 1 KVM node, EBS. Run `99-destroy.sh` when done.
