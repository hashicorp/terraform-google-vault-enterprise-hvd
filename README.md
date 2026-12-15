# Vault Enterprise HVD on GCP GCE

Terraform module aligned with HashiCorp Validated Designs (HVD) to deploy Vault Enterprise on Google Cloud Platform (GCP) using Compute Engine instances. This module deploys Vault Enterprise with integrated storage.

![HVD Vault Architecture diagram](https://raw.githubusercontent.com/hashicorp/terraform-aws-vault-enterprise-hvd/main/docs/images/080-hvd-vault-networking-diagram.png "HVD Vault Architecture diagram")

## Prerequisites

This module requires the following to already be in place in GCP:
- [A Google Cloud project](https://cloud.google.com/storage/docs/projects) with the following:
  - [A VPC network](https://cloud.google.com/vpc/docs/vpc)
  - [A Cloud NAT gateway](https://cloud.google.com/nat/docs/overview)
  - [Secret Manager API enabled](https://cloud.google.com/secret-manager/docs/overview)
  - [Cloud Key Management Service API enabled](https://cloud.google.com/kms/docs) with a Key Ring and Key created (if using auto-unseal)
  - [Cloud Resource Manager API enabled](https://cloud.google.com/resource-manager/docs)
- A [principal](https://cloud.google.com/iam/docs/overview) with the [Compute Admin](https://cloud.google.com/compute/docs/access/iam#compute.admin) role or equivalent

## Authentication to GCP

It is recommended to authenticate to GCP via the [Google Cloud SDK](https://cloud.google.com/sdk/docs/install) tool. If running Terraform non-interactively, you can use a Google Cloud Service Account.

### With the Google Cloud SDK

With the SDK installed locally, authenticate to GCP by running `gcloud auth application-default login`. You can then set the project for the module by setting the `GOOGLE_PROJECT` environment variable.

### With a Service Account

Create a dedicated GCP service account in the target project and download the key file. You can then set the `GOOGLE_APPLICATION_CREDENTIALS` environment variable to be used by Terraform along with the `GOOGLE_PROJECT` variable to set the appropriate project.

## Deployment

Upon first deployment, Vault servers will auto-join and form a fresh cluster. The cluster will be in an uninitialized, sealed state. An operator must then connect to the cluster to initialize Vault. If using Shamir seal, the operator must manually unseal each node. If auto-unseal is used via Google KMS, the Vault nodes will automatically unseal upon initialization.

## Examples

Example deployment scenarios can be found in the `examples` directory of this repo [here](https://github.com/hashicorp/terraform-google-vault-enterprise-hvd/tree/main/examples/README.md). These examples cover multiple capabilities of the module and are meant to serve as a starting point for operators.

## Deployment Options

This module by default deploys on `ubuntu-os-cloud` this can be changed by updating the following;

- `var.compute_image_family`
- `var.compute_image_project`

or by creating  packer image and providing the `var.packer_image` see the [Packer](https://github.com/hashicorp/terraform-google-vault-enterprise-hvd/tree/main/docs/packer.md) for additional detail.

## TLS

There is a helper doc for tls cert generation should you need it [TLS](https://github.com/hashicorp/terraform-google-vault-enterprise-hvd/tree/main/docs/tls.md).

## Cryptography and post-quantum readiness

### Settings

| Variable | Default | Effect |
| --- | --- | --- |
| `vault_tls_min_version` | `null` (Vault's built-in default) | Minimum TLS version on the Vault API listener: `tls12` or `tls13` |
| `vault_tls_cipher_suites` | `null` (Vault's built-in defaults) | TLS 1.2 cipher suites on the Vault API listener. No effect on TLS 1.3 |
| `vault_tls_enforce_strong_keys` | `false` | Stop the startup script before Vault starts when the boot-time certificate check finds an issue, instead of logging a warning |

With these variables unset, the rendered Vault configuration is unchanged.

**Upgrading:** Existing instances keep running the startup script they booted with. The managed instance group's update policy is `OPPORTUNISTIC`, so new settings and the certificate check apply only to instances created after the upgrade. Replace instances (for example with a rolling replace) to apply them.

### Recommended profiles

- **CNSA 1.0 interim:** `vault_tls_min_version = "tls12"` and `vault_tls_cipher_suites = ["TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384", "TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384"]`.
- **Post-quantum hybrid key exchange:** `vault_tls_min_version = "tls13"` and a `vault_version` from the table below. Hybrid key exchange is only available in TLS 1.3.

### Vault versions

First Vault Enterprise release in each line whose TLS stack offers each hybrid group, measured on 2026-12-08 with official `linux_arm64` builds. "Inferred" means the release was not tested and the result is inferred from the Go version it was built with.

| Release line | First with `X25519MLKEM768` | First with `SecP384r1MLKEM1024` |
| --- | --- | --- |
| 1.19.x | 1.19.4 | 1.19.22 |
| 1.20.x | 1.20.0 (inferred) | 1.20.16 |
| 1.21.x | 1.21.0 (inferred) | 1.21.11 |
| 2.x | 2.0.0 | 2.0.0 |

FIPS 140-3 builds offer neither group (measured on 2.2.2 FIPS 140-3).

### Certificates

- Use a P-384 or RSA-3072 (or larger) key for both the leaf certificate and the CA, with SHA-384 signatures.
- At boot, the startup script checks the TLS certificate, its chain and the CA bundle. It logs each certificate's key algorithm, key size or curve and signature algorithm, and checks that the private key matches the certificate. It reports RSA keys under 3072 bits, EC curves other than P-384 or P-521, Ed25519 or Ed448 keys, and SHA-1 or MD5 signatures. Only public certificate data is logged.
- By default, findings are logged as warnings and Vault still starts. Set `vault_tls_enforce_strong_keys = true` to stop the startup script with exit code 8 before Vault starts.

### What Terraform doesn't control

- The TLS stack is part of the Vault binary. Which hybrid groups are offered depends on `vault_version`, not on this module.
- The load balancer is a TCP passthrough load balancer. TLS terminates on the Vault nodes, so the listener settings above apply end to end.
- Clients must offer a hybrid group too. In testing, RHEL 9's default OpenSSL sent only an X25519 key share and connected with classic key exchange.

### Secret handling

- The module passes Secret Manager secret names to the instances, never secret values. Instance metadata holds references only.
- The startup script streams each secret straight to a file readable only by the Vault user. Secrets are never held in shell variables.
- TLS secrets may be stored base64-encoded or as plain PEM.
- **Upgrade note:** `terraform plan` now rejects secret references that are not plain Secret Manager secret IDs, including the full `projects/<project>/secrets/<name>` form. Pass the secret ID only; the project is taken from the provider or `gcloud` configuration.

### Debugging the startup script

- The startup script logs its progress to `/var/log/vault-cloud-init.log`.
- Shell tracing (`set -x`) is off, so commands are no longer echoed to the serial console and startup-script logs, and the startup output is less verbose than in earlier releases. Tracing would print values rendered into the script.
- When a command fails, an error trap logs the line number and exit code. Find the failing command at that line of the rendered startup script.

## Load Balancing

This module supports the deployment of Google's TCP Layer 4 load balancer to sit in front of the Vault cluster. The load balancer can be external (public IP) or internal (private IP) and is configured to use Vault's `sys/health` API endpoint to determine health status of Vault to ensure clients are always directed to a healthy instance when possible.

The variable `load_balancing_scheme` is used to dictate the type of load balancer that should be used and can be set as one of the following values:

- `INTERNAL` - Load balancer should receive an IP address on a private subnet
- `EXTERNAL` - Load balancer should receive a public IP address
- `NONE` - No load balancer should be provisioned

## KMS

This module supports both the Shamir and Auto Unseal (via Google Cloud KMS) seal mechanism. By default, `vault_seal_type` is `gcpckms` and the module uses Auto Unseal, which needs the following two additional variables:

- `gcp_kms_key_ring` - The name of the cryptographic key ring to use
- `gcp_kms_crypto_key` - The name of the cryptographic key to use

To use the Shamir method instead, set `vault_seal_type` to `shamir`.

The module reads the key ring and key through data sources; it does not create them. Create the seal key with purpose `ENCRYPT_DECRYPT` and algorithm `GOOGLE_SYMMETRIC_ENCRYPTION` (AES-256 in GCM mode), and enable automatic rotation.

See [KMS](https://github.com/hashicorp/terraform-google-vault-enterprise-hvd/tree/main/docs/kms.md) docs for helper material on producing the required KMS inputs.

## Module support

This open source software is maintained by the HashiCorp Technical Field Organization, independently of our enterprise products. While our Support Engineering team provides dedicated support for our enterprise offerings, this open source software is not included.

- For help using this open source software, please engage your account team.
- To report bugs/issues with this open source software, please open them directly against this code repository using the GitHub issues feature.

Please note that there is no official Service Level Agreement (SLA) for support of this software as a HashiCorp customer. This software falls under the definition of Community Software/Versions in your Agreement. We appreciate your understanding and collaboration in improving our open source projects.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9 |
| <a name="requirement_google"></a> [google](#requirement\_google) | ~> 5.0 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_google"></a> [google](#provider\_google) | ~> 5.0 |

## Resources

| Name | Type |
|------|------|
| [google_compute_firewall.allow_https](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_firewall) | resource |
| [google_compute_firewall.allow_iap](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_firewall) | resource |
| [google_compute_firewall.allow_vault_health_checks](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_firewall) | resource |
| [google_compute_forwarding_rule.vault_fr](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_forwarding_rule) | resource |
| [google_compute_health_check.vault_auto_healing](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_health_check) | resource |
| [google_compute_instance_template.vault](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_instance_template) | resource |
| [google_compute_region_backend_service.vault_bs](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_region_backend_service) | resource |
| [google_compute_region_health_check.vault_hc](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_region_health_check) | resource |
| [google_compute_region_instance_group_manager.vault](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_region_instance_group_manager) | resource |
| [google_dns_record_set.vault](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/dns_record_set) | resource |
| [google_kms_crypto_key_iam_member.vault_key](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/kms_crypto_key_iam_member) | resource |
| [google_project_iam_custom_role.vault_custom_role](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/project_iam_custom_role) | resource |
| [google_project_iam_custom_role.vault_kms_custom_role](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/project_iam_custom_role) | resource |
| [google_project_iam_member.vault_custom_role](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/project_iam_member) | resource |
| [google_project_iam_member.vault_iam](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/project_iam_member) | resource |
| [google_project_iam_member.vault_iam_kms](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/project_iam_member) | resource |
| [google_service_account.vault_sa](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/service_account) | resource |
| [google_storage_bucket_iam_binding.snapshots_creator](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/storage_bucket_iam_binding) | resource |
| [google_storage_bucket_iam_binding.snapshots_viewer](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/storage_bucket_iam_binding) | resource |
| [google_client_config.current](https://registry.terraform.io/providers/hashicorp/google/latest/docs/data-sources/client_config) | data source |
| [google_compute_network.network](https://registry.terraform.io/providers/hashicorp/google/latest/docs/data-sources/compute_network) | data source |
| [google_compute_subnetwork.subnetwork](https://registry.terraform.io/providers/hashicorp/google/latest/docs/data-sources/compute_subnetwork) | data source |
| [google_compute_zones.available](https://registry.terraform.io/providers/hashicorp/google/latest/docs/data-sources/compute_zones) | data source |
| [google_dns_managed_zone.vault](https://registry.terraform.io/providers/hashicorp/google/latest/docs/data-sources/dns_managed_zone) | data source |
| [google_kms_crypto_key.vault_key](https://registry.terraform.io/providers/hashicorp/google/latest/docs/data-sources/kms_crypto_key) | data source |
| [google_kms_key_ring.vault](https://registry.terraform.io/providers/hashicorp/google/latest/docs/data-sources/kms_key_ring) | data source |
| [google_netblock_ip_ranges.legacy](https://registry.terraform.io/providers/hashicorp/google/latest/docs/data-sources/netblock_ip_ranges) | data source |
| [google_netblock_ip_ranges.new](https://registry.terraform.io/providers/hashicorp/google/latest/docs/data-sources/netblock_ip_ranges) | data source |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | (required) The project ID to host the cluster in (required) | `string` | n/a | yes |
| <a name="input_vault_fqdn"></a> [vault\_fqdn](#input\_vault\_fqdn) | Fully qualified domain name to use for joining peer nodes and optionally DNS | `string` | n/a | yes |
| <a name="input_vault_license_sm_secret_name"></a> [vault\_license\_sm\_secret\_name](#input\_vault\_license\_sm\_secret\_name) | Name of Secret Manager secret containing Vault license. Pass the secret ID (letters, digits, `_` and `-`, up to 255 characters) of a secret in the deployment project, not the secret value. | `string` | n/a | yes |
| <a name="input_vault_snapshot_gcs_bucket_name"></a> [vault\_snapshot\_gcs\_bucket\_name](#input\_vault\_snapshot\_gcs\_bucket\_name) | Name of Google Cloud Storage bucket to hold Vault snapshots | `string` | n/a | yes |
| <a name="input_vault_tls_ca_bundle_sm_secret_name"></a> [vault\_tls\_ca\_bundle\_sm\_secret\_name](#input\_vault\_tls\_ca\_bundle\_sm\_secret\_name) | Name of Secret Manager containing Vault TLS custom CA bundle. Pass the secret ID (letters, digits, `_` and `-`, up to 255 characters) of a secret in the deployment project, not the secret value. The secret may be stored base64-encoded or as plain PEM. | `string` | n/a | yes |
| <a name="input_vault_tls_cert_sm_secret_name"></a> [vault\_tls\_cert\_sm\_secret\_name](#input\_vault\_tls\_cert\_sm\_secret\_name) | Name of Secret Manager containing Vault TLS certificate. Pass the secret ID (letters, digits, `_` and `-`, up to 255 characters) of a secret in the deployment project, not the secret value. The secret may be stored base64-encoded or as plain PEM. | `string` | n/a | yes |
| <a name="input_vault_tls_privkey_sm_secret_name"></a> [vault\_tls\_privkey\_sm\_secret\_name](#input\_vault\_tls\_privkey\_sm\_secret\_name) | Name of Secret Manager containing Vault TLS private key. Pass the secret ID (letters, digits, `_` and `-`, up to 255 characters) of a secret in the deployment project, not the secret value. The secret may be stored base64-encoded or as plain PEM. | `string` | n/a | yes |
| <a name="input_additional_package_names"></a> [additional\_package\_names](#input\_additional\_package\_names) | List of additional repository package names to install | `set(string)` | `[]` | no |
| <a name="input_application_prefix"></a> [application\_prefix](#input\_application\_prefix) | (optional) The prefix to give to cloud entities | `string` | `"vault"` | no |
| <a name="input_auto_join_tag"></a> [auto\_join\_tag](#input\_auto\_join\_tag) | (optional) A list of a tag which will be used by Vault to join other nodes to the cluster. If left blank, the module will use the first entry in `tags` | `list(string)` | `null` | no |
| <a name="input_boot_disk_size"></a> [boot\_disk\_size](#input\_boot\_disk\_size) | (optional) The disk size (GB) to use to create the boot disk | `number` | `30` | no |
| <a name="input_boot_disk_type"></a> [boot\_disk\_type](#input\_boot\_disk\_type) | (optional) The disk type to use to create the boot disk | `string` | `"pd-balanced"` | no |
| <a name="input_cidr_ingress_https_allow"></a> [cidr\_ingress\_https\_allow](#input\_cidr\_ingress\_https\_allow) | CIDR ranges to allow HTTPS traffic inbound to Vault instance(s). | `list(string)` | <pre>[<br/>  "0.0.0.0/0"<br/>]</pre> | no |
| <a name="input_cloud_dns_managed_zone"></a> [cloud\_dns\_managed\_zone](#input\_cloud\_dns\_managed\_zone) | Zone name to create TFE Cloud DNS record in if `create_cloud_dns_record` is set to `true`. | `string` | `null` | no |
| <a name="input_common_labels"></a> [common\_labels](#input\_common\_labels) | (optional) Common labels to apply to GCP resources. | `map(string)` | `{}` | no |
| <a name="input_compute_image_family"></a> [compute\_image\_family](#input\_compute\_image\_family) | (optional) The family name of the image, https://cloud.google.com/compute/docs/images/os-details,defaults to `Ubuntu` | `string` | `"ubuntu-2204-lts"` | no |
| <a name="input_compute_image_project"></a> [compute\_image\_project](#input\_compute\_image\_project) | (optional) The project name of the image, https://cloud.google.com/compute/docs/images/os-details, defaults to `Ubuntu` | `string` | `"ubuntu-os-cloud"` | no |
| <a name="input_create_cloud_dns_record"></a> [create\_cloud\_dns\_record](#input\_create\_cloud\_dns\_record) | Boolean to create Google Cloud DNS record for `vault_fqdn` resolving to load balancer IP. `cloud_dns_managed_zone` is required when `true`. | `bool` | `false` | no |
| <a name="input_enable_auto_healing"></a> [enable\_auto\_healing](#input\_enable\_auto\_healing) | (optional) Enable auto-healing on the Instance Group | `bool` | `false` | no |
| <a name="input_enable_iap"></a> [enable\_iap](#input\_enable\_iap) | (Optional bool) Enable https://cloud.google.com/iap/docs/using-tcp-forwarding#console, defaults to `true`. | `bool` | `true` | no |
| <a name="input_gcp_kms_crypto_key"></a> [gcp\_kms\_crypto\_key](#input\_gcp\_kms\_crypto\_key) | (optional) The name of the KMS crypto key | `string` | `null` | no |
| <a name="input_gcp_kms_key_ring"></a> [gcp\_kms\_key\_ring](#input\_gcp\_kms\_key\_ring) | (optional) The name of the KMS key ring if it exists | `string` | `null` | no |
| <a name="input_gcp_kms_project"></a> [gcp\_kms\_project](#input\_gcp\_kms\_project) | (optional) The project the KMS key ring is in. Can be left blank if project is the same as provider | `string` | `null` | no |
| <a name="input_gcp_kms_region"></a> [gcp\_kms\_region](#input\_gcp\_kms\_region) | (optional) The region the KMS key ring is in. Can be left blank if region is the same as main region | `string` | `null` | no |
| <a name="input_google_service_account_iam_roles"></a> [google\_service\_account\_iam\_roles](#input\_google\_service\_account\_iam\_roles) | (optional) List of IAM roles to give to the Vault service account | `list(string)` | <pre>[<br/>  "roles/secretmanager.secretAccessor",<br/>  "roles/logging.logWriter",<br/>  "roles/monitoring.metricWriter"<br/>]</pre> | no |
| <a name="input_health_check_interval"></a> [health\_check\_interval](#input\_health\_check\_interval) | (optional) How often, in seconds, to send a health check | `number` | `30` | no |
| <a name="input_health_timeout"></a> [health\_timeout](#input\_health\_timeout) | (optional) How long, in seconds, to wait before claiming failure | `number` | `15` | no |
| <a name="input_initial_auto_healing_delay"></a> [initial\_auto\_healing\_delay](#input\_initial\_auto\_healing\_delay) | (optional) The time, in seconds, that the managed instance group waits before it applies autohealing policies | `number` | `1200` | no |
| <a name="input_load_balancing_scheme"></a> [load\_balancing\_scheme](#input\_load\_balancing\_scheme) | (optional) Type of load balancer to use (INTERNAL, EXTERNAL, or NONE) | `string` | `"INTERNAL"` | no |
| <a name="input_machine_type"></a> [machine\_type](#input\_machine\_type) | (optional) The machine type to use for the Vault nodes | `string` | `"n2-standard-2"` | no |
| <a name="input_metadata"></a> [metadata](#input\_metadata) | (optional) Metadata to add to the Compute Instance template | `map(string)` | `null` | no |
| <a name="input_network"></a> [network](#input\_network) | (optional) The VPC network to host the cluster in | `string` | `"default"` | no |
| <a name="input_network_project_id"></a> [network\_project\_id](#input\_network\_project\_id) | (optional) The project that the VPC network lives in. Can be left blank if network is in the same project as provider | `string` | `null` | no |
| <a name="input_network_region"></a> [network\_region](#input\_network\_region) | (optional) The region that the VPC network lives in. Can be left blank if network is in the same region as provider | `string` | `null` | no |
| <a name="input_node_count"></a> [node\_count](#input\_node\_count) | (optional) The number of nodes to create in the pool | `number` | `6` | no |
| <a name="input_packer_image"></a> [packer\_image](#input\_packer\_image) | (optional) The packer image to use | `string` | `null` | no |
| <a name="input_region"></a> [region](#input\_region) | (optional) The region to host the cluster in | `string` | `"us-central1"` | no |
| <a name="input_subnetwork"></a> [subnetwork](#input\_subnetwork) | (optional) The subnet in the VPC network to host the cluster in | `string` | `"default"` | no |
| <a name="input_systemd_dir"></a> [systemd\_dir](#input\_systemd\_dir) | Path to systemd directory for unit files | `string` | `"/lib/systemd/system"` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | (optional) A list containing tags to assign to all resources | `list(string)` | <pre>[<br/>  "vault"<br/>]</pre> | no |
| <a name="input_vault_audit_disk_size"></a> [vault\_audit\_disk\_size](#input\_vault\_audit\_disk\_size) | (optional) The disk size (GB) to use to create the Vault audit log disk | `number` | `50` | no |
| <a name="input_vault_audit_disk_type"></a> [vault\_audit\_disk\_type](#input\_vault\_audit\_disk\_type) | (optional) The disk type to use to create the Vault audit log disk | `string` | `"pd-balanced"` | no |
| <a name="input_vault_custom_role"></a> [vault\_custom\_role](#input\_vault\_custom\_role) | (optional) List of permissions for the Vault custom role | `list(string)` | <pre>[<br/>  "compute.zones.list",<br/>  "compute.instances.list"<br/>]</pre> | no |
| <a name="input_vault_data_disk_size"></a> [vault\_data\_disk\_size](#input\_vault\_data\_disk\_size) | (optional) The disk size (GB) to use to create the Vault data disk | `number` | `100` | no |
| <a name="input_vault_data_disk_type"></a> [vault\_data\_disk\_type](#input\_vault\_data\_disk\_type) | (optional) The disk type to use to create the Vault data disk | `string` | `"pd-ssd"` | no |
| <a name="input_vault_default_lease_ttl_duration"></a> [vault\_default\_lease\_ttl\_duration](#input\_vault\_default\_lease\_ttl\_duration) | The default lease TTL expressed as a time duration in hours, minutes and/or seconds (e.g. `4h30m10s`) | `string` | `"1h"` | no |
| <a name="input_vault_dir_bin"></a> [vault\_dir\_bin](#input\_vault\_dir\_bin) | Path to install Vault Enterprise binary | `string` | `"/usr/bin"` | no |
| <a name="input_vault_dir_config"></a> [vault\_dir\_config](#input\_vault\_dir\_config) | Path to install Vault Enterprise binary | `string` | `"/etc/vault.d"` | no |
| <a name="input_vault_dir_home"></a> [vault\_dir\_home](#input\_vault\_dir\_home) | Path to hold data, plugins and license directories | `string` | `"/opt/vault"` | no |
| <a name="input_vault_dir_logs"></a> [vault\_dir\_logs](#input\_vault\_dir\_logs) | Path to hold Vault file audit device logs | `string` | `"/var/log/vault"` | no |
| <a name="input_vault_disable_mlock"></a> [vault\_disable\_mlock](#input\_vault\_disable\_mlock) | (optional) Disable the server from executing the `mlock` syscall | `bool` | `true` | no |
| <a name="input_vault_enable_ui"></a> [vault\_enable\_ui](#input\_vault\_enable\_ui) | (optional) Enable the Vault UI | `bool` | `true` | no |
| <a name="input_vault_group_name"></a> [vault\_group\_name](#input\_vault\_group\_name) | Name of group to own Vault files and processes | `string` | `"vault"` | no |
| <a name="input_vault_health_endpoints"></a> [vault\_health\_endpoints](#input\_vault\_health\_endpoints) | (optional) The status codes to return when querying Vault's sys/health endpoint | `map(string)` | <pre>{<br/>  "activecode": "200",<br/>  "drsecondarycode": "472",<br/>  "performancestandbycode": "473",<br/>  "perfstandbyok": "true",<br/>  "sealedcode": "503",<br/>  "standbycode": "429",<br/>  "standbyok": "true",<br/>  "uninitcode": "200"<br/>}</pre> | no |
| <a name="input_vault_kms_custom_role"></a> [vault\_kms\_custom\_role](#input\_vault\_kms\_custom\_role) | (optional) List of permissions for the Vault KMS custom role | `list(string)` | <pre>[<br/>  "cloudkms.cryptoKeys.get",<br/>  "cloudkms.cryptoKeyVersions.useToDecrypt",<br/>  "cloudkms.cryptoKeyVersions.useToEncrypt"<br/>]</pre> | no |
| <a name="input_vault_max_lease_ttl_duration"></a> [vault\_max\_lease\_ttl\_duration](#input\_vault\_max\_lease\_ttl\_duration) | The max lease TTL expressed as a time duration in hours, minutes and/or seconds (e.g. `4h30m10s`) | `string` | `"768h"` | no |
| <a name="input_vault_plugin_urls"></a> [vault\_plugin\_urls](#input\_vault\_plugin\_urls) | (optional list) List of Vault plugin fully qualified URLs (example ["https://releases.hashicorp.com/terraform-provider-oraclepaas/1.5.3/terraform-provider-oraclepaas_1.5.3_linux_amd64.zip"] for deployment to Vault plugins directory) | `list(string)` | `[]` | no |
| <a name="input_vault_port_api"></a> [vault\_port\_api](#input\_vault\_port\_api) | TCP port for Vault API listener | `number` | `8200` | no |
| <a name="input_vault_port_cluster"></a> [vault\_port\_cluster](#input\_vault\_port\_cluster) | TCP port for Vault cluster address | `number` | `8201` | no |
| <a name="input_vault_raft_performance_multiplier"></a> [vault\_raft\_performance\_multiplier](#input\_vault\_raft\_performance\_multiplier) | Raft performance multiplier value. Defaults to 5, which is the default Vault value. | `number` | `5` | no |
| <a name="input_vault_seal_type"></a> [vault\_seal\_type](#input\_vault\_seal\_type) | (optional) The seal type to use for Vault. With `shamir`, auto-unseal is disabled: every node, including nodes the managed instance group creates or replaces, starts sealed and must be unsealed manually. | `string` | `"gcpckms"` | no |
| <a name="input_vault_telemetry_config"></a> [vault\_telemetry\_config](#input\_vault\_telemetry\_config) | Enable telemetry for Vault | `map(string)` | `null` | no |
| <a name="input_vault_tls_cipher_suites"></a> [vault\_tls\_cipher\_suites](#input\_vault\_tls\_cipher\_suites) | TLS 1.2 cipher suites accepted by the Vault API listener. Leave `null` to keep Vault's built-in defaults. Has no effect on TLS 1.3 connections. The CNSA 1.0 suites are `TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384` and `TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384`. | `list(string)` | `null` | no |
| <a name="input_vault_tls_disable_client_certs"></a> [vault\_tls\_disable\_client\_certs](#input\_vault\_tls\_disable\_client\_certs) | Disable client authentication for the Vault listener. Must be enabled when tls auth method is used. | `bool` | `true` | no |
| <a name="input_vault_tls_enforce_strong_keys"></a> [vault\_tls\_enforce\_strong\_keys](#input\_vault\_tls\_enforce\_strong\_keys) | Stop the startup script before Vault starts when the TLS certificate, its chain or the CA bundle uses an algorithm below CNSA 1.0 (RSA keys under 3072 bits, EC curves other than P-384 or P-521, Ed25519 or Ed448 keys, SHA-1 or MD5 signatures), or when the private key does not match the certificate. When `false`, these findings are logged as warnings only. | `bool` | `false` | no |
| <a name="input_vault_tls_min_version"></a> [vault\_tls\_min\_version](#input\_vault\_tls\_min\_version) | Minimum TLS version accepted by the Vault API listener. Valid values are `tls12` and `tls13`. Leave `null` to keep Vault's built-in default. `tls13` is required for hybrid post-quantum key exchange. | `string` | `null` | no |
| <a name="input_vault_tls_require_and_verify_client_cert"></a> [vault\_tls\_require\_and\_verify\_client\_cert](#input\_vault\_tls\_require\_and\_verify\_client\_cert) | (optional) Require a client to present a client certificate that validates against system CAs | `bool` | `false` | no |
| <a name="input_vault_user_data_template"></a> [vault\_user\_data\_template](#input\_vault\_user\_data\_template) | (optional) Alternative template file to provide for instance template metadata script. place the file in your local `./templates folder` no path required | `string` | `"google_vault_metadata.sh.tpl"` | no |
| <a name="input_vault_user_name"></a> [vault\_user\_name](#input\_vault\_user\_name) | Name of system user to own Vault files and processes | `string` | `"vault"` | no |
| <a name="input_vault_version"></a> [vault\_version](#input\_vault\_version) | (optional) The version of Vault to use | `string` | `"1.17.3+ent"` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_crypto_inventory"></a> [crypto\_inventory](#output\_crypto\_inventory) | Cryptographic settings and key/certificate references used by this deployment (no secret values). |
| <a name="output_loadbalancer_ip"></a> [loadbalancer\_ip](#output\_loadbalancer\_ip) | The external ip address of the forwarding rule. |
| <a name="output_vault_cli_config"></a> [vault\_cli\_config](#output\_vault\_cli\_config) | Environment variables to configure the Vault CLI |
| <a name="output_zones"></a> [zones](#output\_zones) | n/a |
<!-- END_TF_DOCS -->
