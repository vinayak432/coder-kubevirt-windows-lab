# Troubleshooting

| Symptom | Likely cause / fix |
|---|---|
| `terraform validate`: unsupported argument `nested_virtualization` | Old AWS provider: `terraform init -upgrade`. If still unsupported, create the launch template with `aws ec2 create-launch-template` (CpuOptions: CoreCount, ThreadsPerCore, NestedVirtualization=enabled) and reference its id from the node group. |
| Node group fails to launch | `kvm_core_count` x `kvm_threads_per_core` must equal the instance's vCPUs; instance type must be c8i/m8i/r8i family; Region must offer it (`00-check-prereqs.sh`). |
| `/dev/kvm` missing (`verify-kvm.sh`) | Nested virtualization not active on that node. Check the node's launch template version in the EKS console and the instance's CPU options. Do not continue. |
| VM stuck Scheduling | `kubectl -n coder-workspaces describe vmi`; common: not enough memory on the single KVM node, or PVC in a different AZ than the node. |
| DataVolume clone stuck | `kubectl -n coder-workspaces describe dv <name>`; check RBAC `datavolumes/source` and that `win2022-golden` exists and is not in use. |
| Agent never connects | In guest read `C:\coder\boot.log` and `agent.log`; test `Invoke-WebRequest <access_url>/api/v2/buildinfo` from the guest (NAT/DNS/URL). A cluster-internal access URL is unreachable from outside, set the real NLB URL. |
| Agent connects with old token after restart | Boot disk not re-read: check `boot.log` for "bootstrap disk not found". |
| `kubernetes_manifest` inconsistent result | Add `computed_fields` for the defaulted paths listed in the error. |
| Coder pod cannot create VM objects | Re-apply `k8s/coder/workspace-rbac.yaml`; ServiceAccount name/namespace must match the Helm release. |
