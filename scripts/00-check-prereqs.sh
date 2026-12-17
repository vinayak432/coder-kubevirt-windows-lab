#!/usr/bin/env bash
# Checks local tools and that your instance type supports nested virtualization in your Region.
set -euo pipefail
REGION="${REGION:-us-east-1}"
ITYPE="${KVM_INSTANCE_TYPE:-m8i.2xlarge}"

for t in aws terraform kubectl helm curl jq; do
  command -v "$t" >/dev/null || { echo "MISSING: $t"; exit 1; }
done
echo "Tools OK."

aws sts get-caller-identity >/dev/null && echo "AWS credentials OK."

echo "Checking nested-virtualization support for $ITYPE in $REGION ..."
FEATURES=$(aws ec2 describe-instance-types --region "$REGION" --instance-types "$ITYPE" \
  --query "InstanceTypes[].ProcessorInfo.SupportedFeatures" --output text 2>&1) || {
  echo "describe-instance-types failed (type not offered in this Region?): $FEATURES"; exit 1; }
echo "SupportedFeatures: $FEATURES"
echo "$FEATURES" | grep -q "nested-virtualization" \
  && echo "OK: $ITYPE supports nested virtualization in $REGION." \
  || { echo "BLOCKER: $ITYPE does not report nested-virtualization in $REGION."; exit 1; }

VCPU=$(aws ec2 describe-instance-types --region "$REGION" --instance-types "$ITYPE" \
  --query "InstanceTypes[0].VCpuInfo.DefaultVCpus" --output text)
echo "Default vCPUs: $VCPU  ->  kvm_core_count should be $((VCPU/2)) (threads_per_core=2)."
