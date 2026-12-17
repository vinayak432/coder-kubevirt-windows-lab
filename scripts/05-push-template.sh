#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
command -v coder >/dev/null || { echo "Install the Coder CLI: curl -L https://coder.com/install.sh | sh"; exit 1; }
URL=$(cat .secrets/coder-url)
coder login "$URL"
coder templates push windows-kubevirt -d coder-template/windows-kubevirt --yes
echo "Template pushed. Create a workspace in the UI, or: coder create --template windows-kubevirt my-win"
