terraform {
  required_providers {
    coder = {
      source  = "coder/coder"
      version = ">= 2.0.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.30"
    }
    random = {
      source = "hashicorp/random"
    }
  }
}

provider "coder" {}

variable "use_kubeconfig" {
  type        = bool
  default     = false
  description = "false = use the in-cluster ServiceAccount (Coder running on the same EKS)."
}

variable "namespace" {
  type    = string
  default = "coder-workspaces"
}

variable "golden_pvc_name" {
  type        = string
  default     = "win2022-golden"
  description = "Sysprepped golden disk (see docs/golden-image.md). Must be in var.namespace."
}

variable "storage_class" {
  type    = string
  default = "gp3"
}

# Start with sata/e1000e: they boot on a stock Windows image with no extra drivers.
# Switch to virtio/virtio only after the drivers are installed in the golden image.
variable "disk_bus" {
  type    = string
  default = "sata"
}

variable "nic_model" {
  type    = string
  default = "e1000e"
}

variable "guest_username" {
  type    = string
  default = "developer"
}

provider "kubernetes" {
  config_path = var.use_kubeconfig ? "~/.kube/config" : null
}

data "coder_workspace" "me" {}
data "coder_workspace_owner" "me" {}

data "coder_parameter" "cpu" {
  name         = "cpu"
  display_name = "CPU cores"
  type         = "number"
  default      = "4"
  mutable      = true
  option {
    name  = "2 cores"
    value = "2"
  }
  option {
    name  = "4 cores"
    value = "4"
  }
  option {
    name  = "8 cores"
    value = "8"
  }
}

data "coder_parameter" "memory_gb" {
  name         = "memory_gb"
  display_name = "Memory (GiB)"
  type         = "number"
  default      = "8"
  mutable      = true
  option {
    name  = "8 GiB"
    value = "8"
  }
  option {
    name  = "16 GiB"
    value = "16"
  }
}

data "coder_parameter" "disk_gb" {
  name         = "disk_gb"
  display_name = "Disk (GiB)"
  description  = "Must be >= golden image size (80). Chosen at creation, not changeable."
  type         = "number"
  default      = "100"
  mutable      = false
  validation {
    min = 80
    max = 300
  }
}

data "coder_parameter" "guest_is_admin" {
  name         = "guest_is_admin"
  display_name = "Local administrator rights"
  description  = "Admin lets the developer read the agent token stored in the VM. Leave off unless needed."
  type         = "bool"
  default      = "false"
  mutable      = true
}

locals {
  id_nodash = replace(data.coder_workspace.me.id, "-", "")
  vm_name   = "win-${substr(local.id_nodash, 0, 16)}"
  # Windows NetBIOS computer names are limited to 15 characters.
  hostname    = "ws-${substr(local.id_nodash, 0, 10)}"
  server_name = regex("https?://([^/]+)", data.coder_workspace.me.access_url)[0]
  labels = {
    "app.kubernetes.io/managed-by" = "coder"
    "coder.workspace-id"           = data.coder_workspace.me.id
    "coder.workspace-owner"        = data.coder_workspace_owner.me.name
  }
}

resource "random_password" "guest" {
  length           = 20
  special          = true
  override_special = "!@#%^*-_=+"
  min_upper        = 2
  min_lower        = 2
  min_numeric      = 2
  min_special      = 2
}

resource "coder_agent" "main" {
  os   = "windows"
  arch = "amd64"
  display_apps {
    port_forwarding_helper = true
  }
}

# One-click RDP button via Coder Desktop. Needs Coder Desktop installed on the laptop.
# (Verify the URI format against your Coder version's remote-desktops page.)
resource "coder_app" "rdp" {
  agent_id     = coder_agent.main.id
  slug         = "rdp"
  display_name = "RDP (Coder Desktop)"
  icon         = "/icon/desktop.svg"
  external     = true
  url          = "coder://${local.server_name}/v0/open/ws/${data.coder_workspace.me.name}/agent/main/rdp?username=${var.guest_username}"
}

# Delivered to the guest as a read-only virtual CD (volume label CODERBOOT).
# coder-boot.ps1 in the golden image reads it on EVERY boot, so a new agent
# token on each workspace start is picked up without cloud-init re-running.
resource "kubernetes_secret_v1" "boot" {
  metadata {
    name      = "${local.vm_name}-boot"
    namespace = var.namespace
    labels    = local.labels
  }
  data = {
    coder_agent_token  = coder_agent.main.token
    coder_init_script  = coder_agent.main.init_script
    guest_username     = var.guest_username
    guest_password     = random_password.guest.result
    guest_hostname     = local.hostname
    guest_is_admin     = tostring(data.coder_parameter.guest_is_admin.value)
  }
}

resource "kubernetes_manifest" "vm" {
  depends_on = [kubernetes_secret_v1.boot]

  manifest = {
    apiVersion = "kubevirt.io/v1"
    kind       = "VirtualMachine"
    metadata = {
      name      = local.vm_name
      namespace = var.namespace
      labels    = local.labels
      annotations = {
        "coder.agent-id" = coder_agent.main.id
      }
    }
    spec = {
      # Coder start -> Always, stop -> Halted. The root disk persists while Halted.
      runStrategy = data.coder_workspace.me.transition == "start" ? "Always" : "Halted"

      dataVolumeTemplates = [{
        metadata = {
          name = "${local.vm_name}-root"
        }
        spec = {
          source = {
            pvc = {
              name      = var.golden_pvc_name
              namespace = var.namespace
            }
          }
          storage = {
            accessModes      = ["ReadWriteOnce"]
            storageClassName = var.storage_class
            resources = {
              requests = {
                storage = "${data.coder_parameter.disk_gb.value}Gi"
              }
            }
          }
        }
      }]

      template = {
        metadata = {
          labels = merge(local.labels, { "kubevirt.io/domain" = local.vm_name })
        }
        spec = {
          nodeSelector                  = { workload = "kvm" }
          terminationGracePeriodSeconds = 120
          domain = {
            cpu    = { cores = tonumber(data.coder_parameter.cpu.value) }
            memory = { guest = "${data.coder_parameter.memory_gb.value}Gi" }
            features = {
              acpi = {}
              apic = {}
              hyperv = {
                relaxed   = {}
                vapic     = {}
                spinlocks = { spinlocks = 8191 }
              }
            }
            clock = {
              utc = {}
              timer = {
                hpet   = { present = false }
                pit    = { tickPolicy = "delay" }
                rtc    = { tickPolicy = "catchup" }
                hyperv = {}
              }
            }
            devices = {
              disks = [
                { name = "rootdisk", bootOrder = 1, disk = { bus = var.disk_bus } },
                { name = "bootstrap", cdrom = { bus = "sata" } },
              ]
              interfaces = [{
                name       = "default"
                model      = var.nic_model
                masquerade = {}
              }]
              inputs = [{ name = "tablet", type = "tablet", bus = "usb" }]
            }
          }
          networks = [{ name = "default", pod = {} }]
          volumes = [
            { name = "rootdisk", dataVolume = { name = "${local.vm_name}-root" } },
            { name = "bootstrap", secret = { secretName = kubernetes_secret_v1.boot.metadata[0].name, volumeLabel = "CODERBOOT" } },
          ]
        }
      }
    }
  }
}

resource "coder_metadata" "rdp" {
  resource_id = kubernetes_secret_v1.boot.id
  item {
    key   = "rdp_username"
    value = var.guest_username
  }
  item {
    key       = "rdp_password"
    value     = random_password.guest.result
    sensitive = true
  }
  item {
    key   = "connect"
    value = "coder port-forward ${data.coder_workspace.me.name} --tcp 3399:3389  then  mstsc /v:localhost:3399"
  }
}
