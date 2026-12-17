variable "region" {
  type        = string
  default     = "us-east-1"
  description = "Run scripts/00-check-prereqs.sh to confirm nested virtualization is offered for your instance type in this Region."
}

variable "name" {
  type    = string
  default = "coder-win-lab"
}

variable "vpc_cidr" {
  type    = string
  default = "10.42.0.0/16"
}

variable "kubernetes_version" {
  type        = string
  default     = null
  description = "null = EKS default version. Set e.g. \"1.33\" to pin."
}

variable "api_allowed_cidrs" {
  type        = list(string)
  default     = ["0.0.0.0/0"]
  description = "CIDRs allowed to reach the EKS public API endpoint. Restrict to your public IP/32 for anything beyond a throwaway lab."
}

variable "system_instance_type" {
  type    = string
  default = "t3.large"
}

variable "system_node_count" {
  type    = number
  default = 2
}

# Nested-virtualization node (KVM host for the Windows VMs)
variable "kvm_instance_type" {
  type        = string
  default     = "m8i.2xlarge"
  description = "Must support nested virtualization (c8i/m8i/r8i families per AWS docs)."
}

variable "kvm_core_count" {
  type        = number
  default     = 4
  description = "Physical cores. With threads_per_core=2 this must equal vCPUs/2 of the instance type (m8i.2xlarge = 8 vCPU -> 4)."
}

variable "kvm_threads_per_core" {
  type    = number
  default = 2
}

variable "kvm_node_count" {
  type    = number
  default = 1
}

variable "kvm_root_volume_gb" {
  type    = number
  default = 100
}
