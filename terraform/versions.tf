terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = {
      source = "hashicorp/aws"
      # nested_virtualization in launch-template cpu_options needs a recent
      # provider. If `terraform validate` says the argument is unsupported,
      # run `terraform init -upgrade` first (see docs/troubleshooting.md).
      version = ">= 6.0"
    }
  }
}

provider "aws" {
  region = var.region
}
