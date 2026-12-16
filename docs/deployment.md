# Deployment and verification

## Prerequisites

Python 3.12, Terraform 1.6+, Bash, AWS CLI, and an authorized AWS sandbox account with permissions to provision the listed resources. Configure billing alerts before deploying; AWS usage can cost money. Use a short-lived AWS credential mechanism, not committed access keys.

## Package and plan

From the repository root:

```bash
bash scripts/build.sh
terraform -chdir=terraform init
terraform -chdir=terraform validate
terraform -chdir=terraform plan
```

The packaging script selects Linux x86_64 Python 3.12 wheels for Pillow and boto3. If no compatible wheels are available, use a matching Lambda build environment rather than bundling local macOS/Windows binaries.

Review the plan with an account administrator before applying it. Optional variables can be supplied via a local `terraform.tfvars` copied from the example. Do not commit that file or credentials. After approval, `terraform -chdir=terraform apply` provisions the resources. Keep the state file secure. The SNS subscriber must confirm the email invitation before notifications arrive.

## Manual integration checklist (not yet performed)

- Upload a non-sensitive test PNG or JPEG into the input bucket under `uploads/`.
- Confirm that the output bucket contains a corresponding JPEG in `thumbnails/`.
- Confirm the corresponding DynamoDB metadata item and check CloudWatch logs.
- Upload a revised version under the same key and verify version-specific metadata and outputs.
- Verify the alarm in a controlled test environment and confirm SNS notification delivery.
- Record real test evidence, actual latency and any failures in this README before claiming deployment or performance.

## Cleanup

When finished, remove test objects and their versions and delete markers from both buckets only after checking that none of the data is required. Versioned, nonempty buckets prevent Terraform from destroying them. Review `terraform -chdir=terraform plan -destroy` before using `terraform -chdir=terraform destroy` on this disposable project. Check the AWS console and billing dashboard for remaining resources and charges. Do not destroy shared or production infrastructure.
