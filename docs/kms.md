# KMS

Based on the <https://cloud.google.com/kms/docs/create-encryption-keys> gcloud documentation.

The following will set up the default KMS variables from the example folder for illustration.

The module looks up the key ring in `gcp_kms_region`, or in `region` if that is unset. Create the key ring in the deployment region, or set `gcp_kms_region` to the key ring's location (for example `"global"`).

The Vault seal key must have purpose `ENCRYPT_DECRYPT` (`--purpose "encryption"`) and algorithm `GOOGLE_SYMMETRIC_ENCRYPTION` (AES-256 in GCM mode), with automatic rotation enabled. The module reads the key ring and key through data sources and does not create them.

```sh
# `gcloud config list compute/region` if you want to validate your default region

gcloud kms keyrings create "vault" \
    --location "global"

gcloud kms keys create "vault-key" \
    --location "global" \
    --keyring "vault" \
    --purpose "encryption" \
    --default-algorithm "google-symmetric-encryption" \
    --rotation-period "90d" \
    --next-rotation-time "$(date -u -d '+90 days' +%Y-%m-%dT%H:%M:%SZ)" # GNU date; on macOS use: date -u -v+90d +%Y-%m-%dT%H:%M:%SZ

gcloud kms keys list \
    --location "global" \
    --keyring "vault"
```
