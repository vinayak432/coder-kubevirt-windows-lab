#!/usr/bin/env bash
# Confirms nested virtualization really reached the node (/dev/kvm present).
set -euo pipefail
NODE=$(kubectl get nodes -l workload=kvm -o jsonpath='{.items[0].metadata.name}')
echo "KVM node: $NODE"
kubectl debug "node/$NODE" -it --image=busybox:1.36 --profile=general -- sh -c 'ls -l /host/dev/kvm && echo "/dev/kvm PRESENT"' \
  || { echo "BLOCKER: /dev/kvm missing -> nested virtualization is not active on this node."; exit 1; }
echo "Allocatable KVM devices (KubeVirt device plugin):"
kubectl get node "$NODE" -o jsonpath='{.status.allocatable}' | tr ',' '\n' | grep -i kvm || echo "(devices.kubevirt.io/kvm not shown yet - wait for virt-handler)"
kubectl debug --help >/dev/null 2>&1 && echo "Clean up debug pods: kubectl get pods -A | grep node-debugger"
