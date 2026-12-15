# Copyright IBM Corp. 2024, 2025
# SPDX-License-Identifier: MPL-2.0

output "loadbalancer_ip" {
  description = "The external ip address of the forwarding rule."
  value       = [google_compute_forwarding_rule.vault_fr.*.ip_address]
}

# output "vault_cli_config" {
#   value = "TBD"
# }

output "vault_cli_config" {
  description = "Environment variables to configure the Vault CLI"
  value       = <<-EOF
    %{if var.load_balancing_scheme != "NONE"~}
    export VAULT_ADDR=https://${google_compute_forwarding_rule.vault_fr.*.ip_address[0]}:8200
    %{else~}
    # No load balancer created; set VAULT_ADDR to the IPV4 address of any Vault instance
    export VAULT_ADDR=https://<instance-ipv4>:8200
    %{endif~}
    export VAULT_TLS_SERVER_NAME=${var.vault_fqdn}
    %{if var.vault_tls_ca_bundle_sm_secret_name != null~}
    export VAULT_CACERT=<path/to/ca-certificate>
    %{endif~}
  EOF
}

output "zones" {
  value = slice(data.google_compute_zones.available.names, 0, 3)
}

output "crypto_inventory" {
  description = "Cryptographic settings and key/certificate references used by this deployment (no secret values)."
  value = {
    cloud         = "gcp"
    vault_version = var.vault_version
    listener = {
      api_port                           = var.vault_port_api
      cluster_port                       = var.vault_port_cluster
      tls_min_version                    = var.vault_tls_min_version
      tls_cipher_suites                  = var.vault_tls_cipher_suites
      tls_disable_client_certs           = var.vault_tls_disable_client_certs
      tls_require_and_verify_client_cert = var.vault_tls_require_and_verify_client_cert
    }
    load_balancer = var.load_balancing_scheme == "NONE" ? {
      type            = null
      scheme          = "none"
      tls_termination = null
      } : {
      type            = "passthrough_network"
      scheme          = lower(var.load_balancing_scheme)
      tls_termination = "passthrough"
    }
    tls_material = {
      cert                   = var.vault_tls_cert_sm_secret_name
      key                    = var.vault_tls_privkey_sm_secret_name
      ca_bundle              = var.vault_tls_ca_bundle_sm_secret_name
      startup_check_enforced = var.vault_tls_enforce_strong_keys
    }
    seal = {
      type = var.vault_seal_type
      key  = var.vault_seal_type == "gcpckms" ? "projects/${local.vault_seal_attributes.project}/locations/${local.vault_seal_attributes.region}/keyRings/${local.vault_seal_attributes.key_ring}/cryptoKeys/${local.vault_seal_attributes.crypto_key}" : null
    }
    disk_encryption = {
      key = null
    }
  }
}
