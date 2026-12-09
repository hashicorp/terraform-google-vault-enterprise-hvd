# Copyright IBM Corp. 2024, 2026
# SPDX-License-Identifier: MPL-2.0

mock_provider "google" {
  mock_data "google_compute_zones" {
    defaults = {
      names = ["us-central1-a", "us-central1-b", "us-central1-c"]
    }
  }

  mock_data "google_compute_subnetwork" {
    defaults = {
      self_link = "https://www.googleapis.com/compute/v1/projects/vault-project/regions/us-central1/subnetworks/vault-subnet"
    }
  }

  mock_data "google_kms_key_ring" {
    defaults = {
      id = "projects/vault-project/locations/us-central1/keyRings/vault-keyring"
    }
  }

  mock_data "google_kms_crypto_key" {
    defaults = {
      id = "projects/vault-project/locations/us-central1/keyRings/vault-keyring/cryptoKeys/vault-key"
    }
  }
}

variables {
  project_id                         = "vault-project"
  region                             = "us-central1"
  vault_fqdn                         = "vault.example.com"
  tags                               = ["vault"]
  vault_license_sm_secret_name       = "vault-license"
  vault_tls_cert_sm_secret_name      = "vault-cert"
  vault_tls_privkey_sm_secret_name   = "vault-key"
  vault_tls_ca_bundle_sm_secret_name = "vault-ca"
  vault_snapshot_gcs_bucket_name     = "vault-snapshots"
}

run "tls_listener_settings_not_rendered_by_default" {
  command = plan

  variables {
    gcp_kms_key_ring   = "vault-keyring"
    gcp_kms_crypto_key = "vault-key"
  }

  assert {
    condition     = !strcontains(google_compute_instance_template.vault.metadata_startup_script, "tls_min_version") && !strcontains(google_compute_instance_template.vault.metadata_startup_script, "tls_cipher_suites")
    error_message = "tls_min_version and tls_cipher_suites must not be written to server.hcl when the variables are null."
  }

  assert {
    condition     = strcontains(google_compute_instance_template.vault.metadata_startup_script, "Set vault_tls_enforce_strong_keys = true to stop startup on these findings.") && !strcontains(google_compute_instance_template.vault.metadata_startup_script, "exit_script 8")
    error_message = "Certificate findings must only be logged as warnings when vault_tls_enforce_strong_keys is false."
  }

  assert {
    condition     = strcontains(google_compute_instance_template.vault.metadata_startup_script, "check_cert_algorithms \"$VAULT_DIR_TLS/ca.pem\" \"CA bundle\"") && strcontains(google_compute_instance_template.vault.metadata_startup_script, "export VAULT_CACERT=")
    error_message = "The CA bundle must be checked and exported to the Vault CLI when vault_tls_ca_bundle_sm_secret_name is set."
  }
}

run "tls_listener_settings_rendered_when_set" {
  command = plan

  variables {
    gcp_kms_key_ring              = "vault-keyring"
    gcp_kms_crypto_key            = "vault-key"
    vault_tls_min_version         = "tls13"
    vault_tls_cipher_suites       = ["TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384", "TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384"]
    vault_tls_enforce_strong_keys = true
  }

  assert {
    condition     = can(regex("tls_min_version\\s+= \"tls13\"", google_compute_instance_template.vault.metadata_startup_script))
    error_message = "tls_min_version must be rendered in the listener when vault_tls_min_version is set."
  }

  assert {
    condition     = can(regex("tls_cipher_suites\\s+= \"TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384,TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384\"", google_compute_instance_template.vault.metadata_startup_script))
    error_message = "tls_cipher_suites must be rendered as a comma-separated string when vault_tls_cipher_suites is set."
  }

  assert {
    condition     = strcontains(google_compute_instance_template.vault.metadata_startup_script, "exit_script 8")
    error_message = "Certificate findings must stop the startup script when vault_tls_enforce_strong_keys is true."
  }
}

run "ca_bundle_checks_skipped_without_ca_bundle" {
  command = plan

  variables {
    gcp_kms_key_ring                   = "vault-keyring"
    gcp_kms_crypto_key                 = "vault-key"
    vault_tls_ca_bundle_sm_secret_name = null
  }

  assert {
    condition     = !strcontains(google_compute_instance_template.vault.metadata_startup_script, "\"CA bundle\"") && !strcontains(google_compute_instance_template.vault.metadata_startup_script, "VAULT_CACERT")
    error_message = "The CA bundle check and VAULT_CACERT must be omitted when vault_tls_ca_bundle_sm_secret_name is null."
  }
}

run "invalid_tls_min_version_rejected" {
  command = plan

  variables {
    gcp_kms_key_ring      = "vault-keyring"
    gcp_kms_crypto_key    = "vault-key"
    vault_tls_min_version = "tls11"
  }

  expect_failures = [
    var.vault_tls_min_version,
  ]
}

run "startup_script_shell_safety" {
  command = plan

  variables {
    gcp_kms_key_ring   = "vault-keyring"
    gcp_kms_crypto_key = "vault-key"
  }

  assert {
    condition     = strcontains(google_compute_instance_template.vault.metadata_startup_script, "set -Eeuo pipefail\ntrap 'log \"ERROR\" \"Command failed at line $LINENO (exit $?)\"' ERR\n")
    error_message = "The startup script must use set -Eeuo pipefail followed by the line-number ERR trap."
  }

  assert {
    condition     = !can(regex("set -[a-zA-Z]*x", google_compute_instance_template.vault.metadata_startup_script)) && !strcontains(google_compute_instance_template.vault.metadata_startup_script, "BASH_COMMAND")
    error_message = "The startup script must not enable shell tracing or log $BASH_COMMAND."
  }
}

run "invalid_secret_reference_rejected" {
  command = plan

  variables {
    gcp_kms_key_ring                 = "vault-keyring"
    gcp_kms_crypto_key               = "vault-key"
    vault_tls_privkey_sm_secret_name = "-----BEGIN PRIVATE KEY-----"
  }

  expect_failures = [
    var.vault_tls_privkey_sm_secret_name,
  ]
}

run "crypto_inventory_holds_references_only" {
  command = plan

  variables {
    gcp_kms_key_ring      = "vault-keyring"
    gcp_kms_crypto_key    = "vault-key"
    vault_tls_min_version = "tls13"
  }

  assert {
    condition     = output.crypto_inventory.listener.tls_min_version == "tls13" && output.crypto_inventory.load_balancer.tls_termination == "passthrough"
    error_message = "crypto_inventory must report the listener settings and TCP passthrough load balancing."
  }

  assert {
    condition     = output.crypto_inventory.cloud == "gcp" && output.crypto_inventory.load_balancer.type == "passthrough_network" && output.crypto_inventory.load_balancer.scheme == "internal"
    error_message = "crypto_inventory must report cloud gcp and an internal passthrough Network Load Balancer by default."
  }

  assert {
    condition     = output.crypto_inventory.tls_material.cert == "vault-cert" && output.crypto_inventory.tls_material.key == "vault-key" && output.crypto_inventory.tls_material.ca_bundle == "vault-ca"
    error_message = "crypto_inventory must report the Secret Manager secret names of the TLS material."
  }

  assert {
    condition     = output.crypto_inventory.seal.key == "projects/vault-project/locations/us-central1/keyRings/vault-keyring/cryptoKeys/vault-key" && output.crypto_inventory.disk_encryption.key == null
    error_message = "crypto_inventory must report the full Cloud KMS seal key resource name and no disk encryption key."
  }
}

run "shamir_without_seal_key_inputs" {
  command = plan

  variables {
    vault_seal_type = "shamir"
  }

  assert {
    condition     = !strcontains(google_compute_instance_template.vault.metadata_startup_script, "seal \"gcpckms\"")
    error_message = "The gcpckms seal stanza must not be rendered when vault_seal_type is shamir."
  }

  assert {
    condition     = output.crypto_inventory.seal.key == null
    error_message = "crypto_inventory must report no seal key when vault_seal_type is shamir."
  }
}

run "crypto_inventory_without_load_balancer" {
  command = plan

  variables {
    gcp_kms_key_ring      = "vault-keyring"
    gcp_kms_crypto_key    = "vault-key"
    load_balancing_scheme = "NONE"
  }

  assert {
    condition     = output.crypto_inventory.load_balancer.scheme == "none" && output.crypto_inventory.load_balancer.type == null && output.crypto_inventory.load_balancer.tls_termination == null
    error_message = "crypto_inventory must report no load balancer when load_balancing_scheme is NONE."
  }
}

run "gcpckms_without_kms_inputs_fails" {
  command = plan

  variables {
    vault_seal_type = "gcpckms"
  }

  expect_failures = [
    var.gcp_kms_key_ring,
    var.gcp_kms_crypto_key,
  ]
}
