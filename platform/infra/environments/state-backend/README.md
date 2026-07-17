# State backend

One S3 bucket (versioned, KMS-encrypted, TLS-only, public access blocked)
that every other Terraform root module in this repo uses as its backend.
Bucket name: `dark-factory-terraform-state-<account-id>`.

Uses Terraform's native S3 state locking (`use_lockfile = true`, supported
since Terraform 1.10 — no DynamoDB lock table needed).

## Apply order

This must be applied **before** `environments/core` or any
`environments/apps/*`, since they configure an S3 backend pointing at the
bucket this creates. Chicken-and-egg is avoided by keeping this root
module's own state local (see `main.tf` comment) — it's small and
low-churn, local state is fine for it specifically.

## Backend config template for every other root module

```hcl
terraform {
  backend "s3" {
    bucket       = "dark-factory-terraform-state-<account-id>"
    key          = "platform-core/terraform.tfstate"  # or apps/<name>/terraform.tfstate
    region       = "ap-southeast-2"
    use_lockfile = true
    encrypt      = true
  }
}
```

Per the doc's non-negotiable constraint: platform-core state and every
app's state each get their own `key`, never shared.
