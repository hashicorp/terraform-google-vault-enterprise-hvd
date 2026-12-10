# Copyright IBM Corp. 2024, 2025
# SPDX-License-Identifier: MPL-2.0


#-----------------------------------------------------------------------------------
# Common
#-----------------------------------------------------------------------------------
variable "project_id" {
  type        = string
  description = "(required) The project ID to host the cluster in (required)"
}

variable "region" {
  type        = string
  description = "(optional) The region to host the cluster in"
  default     = "us-central1"
}

variable "vault_fqdn" {
  type        = string
  description = "Fully qualified domain name to use for joining peer nodes and optionally DNS"
  nullable    = false
}

variable "tags" {
  type        = list(string)
  description = "(optional) A list containing tags to assign to all resources"
  default     = ["vault"]
}

variable "common_labels" {
  type        = map(string)
  description = "(optional) Common labels to apply to GCP resources."
  default     = {}
}

variable "application_prefix" {
  type        = string
  description = "(optional) The prefix to give to cloud entities"
  default     = "vault"
}

#------------------------------------------------------------------------------
# prereqs
#------------------------------------------------------------------------------
variable "vault_license_sm_secret_name" {
  type        = string
  description = "Name of Secret Manager secret containing Vault license. Pass the secret ID (letters, digits, `_` and `-`, up to 255 characters) of a secret in the deployment project, not the secret value."

  validation {
    condition     = can(regex("^[a-zA-Z0-9_-]{1,255}$", var.vault_license_sm_secret_name))
    error_message = "Value must be a Secret Manager secret ID: 1 to 255 letters, digits, `_` or `-`."
  }
}

variable "vault_tls_cert_sm_secret_name" {
  type        = string
  description = "Name of Secret Manager containing Vault TLS certificate. Pass the secret ID (letters, digits, `_` and `-`, up to 255 characters) of a secret in the deployment project, not the secret value. The secret may be stored base64-encoded or as plain PEM."

  validation {
    condition     = can(regex("^[a-zA-Z0-9_-]{1,255}$", var.vault_tls_cert_sm_secret_name))
    error_message = "Value must be a Secret Manager secret ID: 1 to 255 letters, digits, `_` or `-`."
  }
}

variable "vault_tls_privkey_sm_secret_name" {
  type        = string
  description = "Name of Secret Manager containing Vault TLS private key. Pass the secret ID (letters, digits, `_` and `-`, up to 255 characters) of a secret in the deployment project, not the secret value. The secret may be stored base64-encoded or as plain PEM."

  validation {
    condition     = can(regex("^[a-zA-Z0-9_-]{1,255}$", var.vault_tls_privkey_sm_secret_name))
    error_message = "Value must be a Secret Manager secret ID: 1 to 255 letters, digits, `_` or `-`."
  }
}

variable "vault_tls_ca_bundle_sm_secret_name" {
  type        = string
  description = "Name of Secret Manager containing Vault TLS custom CA bundle. Pass the secret ID (letters, digits, `_` and `-`, up to 255 characters) of a secret in the deployment project, not the secret value. The secret may be stored base64-encoded or as plain PEM."
  nullable    = true

  validation {
    condition     = var.vault_tls_ca_bundle_sm_secret_name == null ? true : can(regex("^[a-zA-Z0-9_-]{1,255}$", var.vault_tls_ca_bundle_sm_secret_name))
    error_message = "Value must be null or a Secret Manager secret ID: 1 to 255 letters, digits, `_` or `-`."
  }
}

variable "gcp_kms_project" {
  type        = string
  description = "(optional) The project the KMS key ring is in. Can be left blank if project is the same as provider"
  default     = null
}

variable "gcp_kms_region" {
  type        = string
  description = "(optional) The region the KMS key ring is in. Can be left blank if region is the same as main region"
  default     = null
}

variable "gcp_kms_key_ring" {
  type        = string
  description = "(optional) The name of the KMS key ring if it exists"
  default     = null

  validation {
    condition     = var.vault_seal_type != "gcpckms" || var.gcp_kms_key_ring != null
    error_message = "`gcp_kms_key_ring` must be set when `vault_seal_type` is `gcpckms`."
  }
}

variable "gcp_kms_crypto_key" {
  type        = string
  description = "(optional) The name of the KMS crypto key"
  default     = null

  validation {
    condition     = var.vault_seal_type != "gcpckms" || var.gcp_kms_crypto_key != null
    error_message = "`gcp_kms_crypto_key` must be set when `vault_seal_type` is `gcpckms`."
  }
}

#------------------------------------------------------------------------------
# Vault configuration settings
#------------------------------------------------------------------------------
variable "vault_version" {
  type        = string
  description = "(optional) The version of Vault to use"
  default     = "1.17.3+ent"
}

variable "vault_disable_mlock" {
  type        = bool
  description = "(optional) Disable the server from executing the `mlock` syscall"
  default     = true
}

variable "vault_enable_ui" {
  type        = bool
  description = "(optional) Enable the Vault UI"
  default     = true
}

variable "vault_default_lease_ttl_duration" {
  type        = string
  description = "The default lease TTL expressed as a time duration in hours, minutes and/or seconds (e.g. `4h30m10s`)"
  default     = "1h"

  validation {
    condition     = can(regex("^([[:digit:]]+h)*([[:digit:]]+m)*([[:digit:]]+s)*$", var.vault_default_lease_ttl_duration))
    error_message = "Value must be a combination of hours (h), minutes (m) and/or seconds (s). e.g. `4h30m10s`"
  }
}

variable "vault_max_lease_ttl_duration" {
  type        = string
  description = "The max lease TTL expressed as a time duration in hours, minutes and/or seconds (e.g. `4h30m10s`)"
  default     = "768h"

  validation {
    condition     = can(regex("^([[:digit:]]+h)*([[:digit:]]+m)*([[:digit:]]+s)*$", var.vault_max_lease_ttl_duration))
    error_message = "Value must be a combination of hours (h), minutes (m) and/or seconds (s). e.g. `4h30m10s`"
  }
}

variable "vault_port_api" {
  type        = number
  description = "TCP port for Vault API listener"
  default     = 8200
}

variable "vault_port_cluster" {
  type        = number
  description = "TCP port for Vault cluster address"
  default     = 8201
}
variable "vault_telemetry_config" {
  type        = map(string)
  description = "Enable telemetry for Vault"
  default     = null

  validation {
    condition     = var.vault_telemetry_config == null || can(tomap(var.vault_telemetry_config))
    error_message = "Telemetry config must be provided as a map of key-value pairs."
  }
}
variable "vault_tls_disable_client_certs" {
  type        = bool
  description = "Disable client authentication for the Vault listener. Must be enabled when tls auth method is used."
  default     = true
}

variable "vault_tls_require_and_verify_client_cert" {
  type        = bool
  description = "(optional) Require a client to present a client certificate that validates against system CAs"
  default     = false
}

variable "vault_tls_min_version" {
  type        = string
  description = "Minimum TLS version accepted by the Vault API listener. Valid values are `tls12` and `tls13`. Leave `null` to keep Vault's built-in default. `tls13` is required for hybrid post-quantum key exchange."
  default     = null

  validation {
    condition     = var.vault_tls_min_version == null ? true : contains(["tls12", "tls13"], var.vault_tls_min_version)
    error_message = "Value must be null, `tls12` or `tls13`."
  }
}

variable "vault_tls_cipher_suites" {
  type        = list(string)
  description = "TLS 1.2 cipher suites accepted by the Vault API listener. Leave `null` to keep Vault's built-in defaults. Has no effect on TLS 1.3 connections. The CNSA 1.0 suites are `TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384` and `TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384`."
  default     = null
}

variable "vault_tls_enforce_strong_keys" {
  type        = bool
  description = "Stop the startup script before Vault starts when the TLS certificate, its chain or the CA bundle uses an algorithm below CNSA 1.0 (RSA keys under 3072 bits, EC curves other than P-384 or P-521, Ed25519 or Ed448 keys, SHA-1 or MD5 signatures), or when the private key does not match the certificate. When `false`, these findings are logged as warnings only."
  default     = false
}

variable "vault_seal_type" {
  type        = string
  description = "(optional) The seal type to use for Vault. With `shamir`, auto-unseal is disabled: every node, including nodes the managed instance group creates or replaces, starts sealed and must be unsealed manually."
  default     = "gcpckms"

  validation {
    condition     = var.vault_seal_type == "shamir" || var.vault_seal_type == "gcpckms"
    error_message = "The seal type must be shamir or gcpckms."
  }
}

variable "auto_join_tag" {
  type        = list(string)
  description = "(optional) A list of a tag which will be used by Vault to join other nodes to the cluster. If left blank, the module will use the first entry in `tags`"
  default     = null
}

#------------------------------------------------------------------------------
# System paths and settings
#------------------------------------------------------------------------------
variable "additional_package_names" {
  type        = set(string)
  description = "List of additional repository package names to install"
  default     = []
}

variable "vault_user_name" {
  type        = string
  description = "Name of system user to own Vault files and processes"
  default     = "vault"
}

variable "vault_group_name" {
  type        = string
  description = "Name of group to own Vault files and processes"
  default     = "vault"
}

variable "systemd_dir" {
  type        = string
  description = "Path to systemd directory for unit files"
  default     = "/lib/systemd/system"
}

variable "vault_dir_bin" {
  type        = string
  description = "Path to install Vault Enterprise binary"
  default     = "/usr/bin"
}

variable "vault_dir_config" {
  type        = string
  description = "Path to install Vault Enterprise binary"
  default     = "/etc/vault.d"
}

variable "vault_dir_home" {
  type        = string
  description = "Path to hold data, plugins and license directories"
  default     = "/opt/vault"
}

variable "vault_dir_logs" {
  type        = string
  description = "Path to hold Vault file audit device logs"
  default     = "/var/log/vault"
}

variable "vault_plugin_urls" {
  type        = list(string)
  default     = []
  description = "(optional list) List of Vault plugin fully qualified URLs (example [\"https://releases.hashicorp.com/terraform-provider-oraclepaas/1.5.3/terraform-provider-oraclepaas_1.5.3_linux_amd64.zip\"] for deployment to Vault plugins directory)"
  # validation {
  #   condition     = "is url"
  #   error_message = "value is not url"
  # }
}

variable "vault_raft_performance_multiplier" {
  description = "Raft performance multiplier value. Defaults to 5, which is the default Vault value."
  type        = number
  default     = 5

  validation {
    condition     = var.vault_raft_performance_multiplier >= 1 && var.vault_raft_performance_multiplier <= 10
    error_message = "Raft performance multiplier must be an integer between 1 and 10."
  }

  validation {
    condition     = var.vault_raft_performance_multiplier == floor(var.vault_raft_performance_multiplier)
    error_message = "Raft performance multiplier must be an integer."
  }
}

#-----------------------------------------------------------------------------------
# Networking
#-----------------------------------------------------------------------------------
variable "network" {
  type        = string
  description = "(optional) The VPC network to host the cluster in"
  default     = "default"
}

variable "subnetwork" {
  type        = string
  description = "(optional) The subnet in the VPC network to host the cluster in"
  default     = "default"
}

variable "network_project_id" {
  type        = string
  description = "(optional) The project that the VPC network lives in. Can be left blank if network is in the same project as provider"
  default     = null
}

variable "network_region" {
  type        = string
  description = "(optional) The region that the VPC network lives in. Can be left blank if network is in the same region as provider"
  default     = null
}

variable "cidr_ingress_https_allow" {
  type        = list(string)
  description = "CIDR ranges to allow HTTPS traffic inbound to Vault instance(s)."
  default     = ["0.0.0.0/0"]
}

#-----------------------------------------------------------------------------------
# DNS
#-----------------------------------------------------------------------------------
variable "create_cloud_dns_record" {
  type        = bool
  description = "Boolean to create Google Cloud DNS record for `vault_fqdn` resolving to load balancer IP. `cloud_dns_managed_zone` is required when `true`."
  default     = false
}

variable "cloud_dns_managed_zone" {
  type        = string
  description = "Zone name to create TFE Cloud DNS record in if `create_cloud_dns_record` is set to `true`."
  default     = null
}

#-----------------------------------------------------------------------------------
# Compute
#-----------------------------------------------------------------------------------
variable "node_count" {
  type        = number
  description = "(optional) The number of nodes to create in the pool"
  default     = 6
}

variable "vault_user_data_template" {
  type        = string
  description = "(optional) Alternative template file to provide for instance template metadata script. place the file in your local `./templates folder` no path required"
  default     = "google_vault_metadata.sh.tpl"
  validation {
    condition     = can(fileexists("${path.cwd}/templates/${var.vault_user_data_template}") || fileexists("${path.module}/templates/${var.vault_user_data_template}"))
    error_message = "File `${path.cwd}/templates/${var.vault_user_data_template}` or `${path.module}/templates/${var.vault_user_data_template} not found or not readable"
  }
}

variable "compute_image_family" {
  type        = string
  description = "(optional) The family name of the image, https://cloud.google.com/compute/docs/images/os-details,defaults to `Ubuntu`"
  default     = "ubuntu-2204-lts"
}

variable "compute_image_project" {
  type        = string
  description = "(optional) The project name of the image, https://cloud.google.com/compute/docs/images/os-details, defaults to `Ubuntu`"
  default     = "ubuntu-os-cloud"
}

# Rename to vm_custom_image_name (or similar)
variable "packer_image" {
  type        = string
  description = "(optional) The packer image to use"
  default     = null
}

variable "boot_disk_type" {
  type        = string
  description = "(optional) The disk type to use to create the boot disk"
  default     = "pd-balanced"

  validation {
    condition     = var.boot_disk_type == "pd-ssd" || var.boot_disk_type == "local-ssd" || var.boot_disk_type == "pd-balanced" || var.boot_disk_type == "pd-standard"
    error_message = "The value must be either pd-ssd, local-ssd, pd-balanced, pd-standard."
  }
}

variable "boot_disk_size" {
  type        = number
  description = "(optional) The disk size (GB) to use to create the boot disk"
  default     = 30
}

variable "vault_data_disk_type" {
  type        = string
  description = "(optional) The disk type to use to create the Vault data disk"
  default     = "pd-ssd"

  validation {
    condition     = var.vault_data_disk_type == "pd-ssd" || var.vault_data_disk_type == "local-ssd" || var.vault_data_disk_type == "pd-balanced" || var.vault_data_disk_type == "pd-standard"
    error_message = "The value must be either pd-ssd, local-ssd, pd-balanced, pd-standard."
  }
}

variable "vault_data_disk_size" {
  type        = number
  description = "(optional) The disk size (GB) to use to create the Vault data disk"
  default     = 100
}

variable "vault_audit_disk_type" {
  type        = string
  description = "(optional) The disk type to use to create the Vault audit log disk"
  default     = "pd-balanced"

  validation {
    condition     = var.vault_audit_disk_type == "pd-ssd" || var.vault_audit_disk_type == "local-ssd" || var.vault_audit_disk_type == "pd-balanced" || var.vault_audit_disk_type == "pd-standard"
    error_message = "The value must be either pd-ssd, local-ssd, pd-balanced, pd-standard."
  }
}

variable "vault_audit_disk_size" {
  type        = number
  description = "(optional) The disk size (GB) to use to create the Vault audit log disk"
  default     = 50
}

variable "machine_type" {
  type        = string
  description = "(optional) The machine type to use for the Vault nodes"
  default     = "n2-standard-2"
}

variable "metadata" {
  type        = map(string)
  description = "(optional) Metadata to add to the Compute Instance template"
  default     = null
}

variable "enable_auto_healing" {
  type        = bool
  description = "(optional) Enable auto-healing on the Instance Group"
  default     = false
}

variable "initial_auto_healing_delay" {
  type        = number
  description = "(optional) The time, in seconds, that the managed instance group waits before it applies autohealing policies"
  default     = 1200 #300

  validation {
    condition     = var.initial_auto_healing_delay >= 0 && var.initial_auto_healing_delay <= 3600
    error_message = "The value must be greater than or equal to 0 and less than or equal to 3600s."
  }
}

variable "enable_iap" {
  type        = bool
  default     = true
  description = "(Optional bool) Enable https://cloud.google.com/iap/docs/using-tcp-forwarding#console, defaults to `true`. "
}

#-----------------------------------------------------------------------------------
# IAM variables
#-----------------------------------------------------------------------------------
variable "google_service_account_iam_roles" {
  type        = list(string)
  description = "(optional) List of IAM roles to give to the Vault service account"
  default = [
    "roles/secretmanager.secretAccessor",
    "roles/logging.logWriter",
    "roles/monitoring.metricWriter",
  ]
}

variable "vault_kms_custom_role" {
  description = "(optional) List of permissions for the Vault KMS custom role"
  type        = list(string)
  default = [
    "cloudkms.cryptoKeys.get",
    "cloudkms.cryptoKeyVersions.useToDecrypt",
    "cloudkms.cryptoKeyVersions.useToEncrypt",
  ]
}

variable "vault_custom_role" {
  description = "(optional) List of permissions for the Vault custom role"
  type        = list(string)
  default = [
    # Auto join
    "compute.zones.list",
    "compute.instances.list",
  ]
}

#------------------------------------------------------------------------------
# GCS
#------------------------------------------------------------------------------
variable "vault_snapshot_gcs_bucket_name" {
  type        = string
  description = "Name of Google Cloud Storage bucket to hold Vault snapshots"
  nullable    = true
}

#-----------------------------------------------------------------------------------
# Load Balancer variables
#-----------------------------------------------------------------------------------
variable "load_balancing_scheme" {
  type        = string
  description = "(optional) Type of load balancer to use (INTERNAL, EXTERNAL, or NONE)"
  default     = "INTERNAL"

  validation {
    condition     = var.load_balancing_scheme == "INTERNAL" || var.load_balancing_scheme == "EXTERNAL" || var.load_balancing_scheme == "NONE"
    error_message = "The load balancing scheme must be INTERNAL, EXTERNAL, or NONE."
  }
}

variable "vault_health_endpoints" {
  type        = map(string)
  description = "(optional) The status codes to return when querying Vault's sys/health endpoint"
  default = {
    standbyok              = "true"
    perfstandbyok          = "true"
    activecode             = "200"
    standbycode            = "429"
    drsecondarycode        = "472"
    performancestandbycode = "473"
    sealedcode             = "503"

    # Allow unitialized clusters to be considered healthy. Default is 501.
    uninitcode = "200"
  }
}

variable "health_check_interval" {
  type        = number
  description = "(optional) How often, in seconds, to send a health check"
  default     = 30
}

variable "health_timeout" {
  type        = number
  description = "(optional) How long, in seconds, to wait before claiming failure"
  default     = 15
}

