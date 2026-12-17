#!/usr/bin/env bash
# Usage: ISO_URL=https://.../windows_server_2022.iso scripts/04-golden-builder.sh
set -euo pipefail
cd "$(dirname "$0")/.."
: "${ISO_URL:?Set ISO_URL to a Windows Server 2022 ISO you are licensed to use (e.g. the Microsoft evaluation ISO)}"
python3 -c "import sys;print(open('k8s/golden/builder.yaml.tpl').read().replace('__ISO_URL__',sys.argv[1]))" "$ISO_URL" | kubectl apply -f -
echo "Waiting for CDI imports (ISO is several GB)..."
kubectl -n coder-workspaces wait dv/win2022-iso --for condition=Ready --timeout=40m
kubectl -n coder-workspaces wait dv/win2022-golden --for condition=Ready --timeout=10m
echo "Start the builder and open the console:"
echo "  virtctl start win-golden-builder -n coder-workspaces"
echo "  virtctl vnc  win-golden-builder -n coder-workspaces"
echo "Then follow docs/golden-image.md"
