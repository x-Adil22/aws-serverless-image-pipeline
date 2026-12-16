# Serverless Image Processing & Backup Pipeline on AWS

![Python](https://img.shields.io/badge/Python-3.12-3776AB) ![AWS](https://img.shields.io/badge/AWS-Serverless-FF9900) ![Terraform](https://img.shields.io/badge/IaC-Terraform-7B42BC)

An event-driven portfolio project for processing uploaded images into thumbnails, preserving versioned source objects, recording metadata, and monitoring failures. Infrastructure is defined using Terraform, with a GitHub Actions workflow for automated testing and validation.

**Status:** Starter implementation with five passing local tests. AWS deployment, package build, Terraform provider validation and live integration tests are not yet verified. No measured production reliability or cost savings are claimed.

## Architecture

```mermaid
flowchart TD
    U[Image upload] --> S[Private S3 input bucket / uploads]
    S -->|ObjectCreated| L[AWS Lambda / Python + Pillow]
    S -. Original versions retained .-> V[S3 version history]
    L --> T[Private S3 output bucket / thumbnails]
    L --> D[DynamoDB processing metadata]
    L --> C[CloudWatch logs and metrics]
    C --> A[CloudWatch error alarm]
    A --> N[SNS email notification]
```

## Features

- **Event-driven processing:** S3 object creation events invoke Lambda automatically; separate input and output buckets prevent recursive triggers.
- **Image transformation:** Pillow converts JPEG, PNG and WebP images to JPEG thumbnails up to 512 × 512 pixels while retaining the aspect ratio.
- **Recovery:** S3 versioning preserves previous object versions in both buckets. This is same-bucket version recovery, not an independent cross-account disaster-recovery backup.
- **Metadata:** DynamoDB stores source key, source version, output key and file sizes. A deterministic event identifier allows completed events to be skipped on retry.
- **Security:** Private buckets, SSE-S3 encryption and scoped IAM permissions. No AWS credentials are stored in the repository.
- **Observability:** CloudWatch logs, error metrics, alarms and optional SNS email notification.
- **Automation:** Terraform provisions infrastructure; GitHub Actions runs tests and Terraform validation without deploying cloud resources.

## Technology stack

| Component | Technology |
|---|---|
| Event source and storage | Amazon S3 |
| Compute | AWS Lambda (Python 3.12, x86_64) |
| Image processing | Pillow |
| Metadata | Amazon DynamoDB (on-demand) |
| Access control | AWS IAM |
| Monitoring and alerts | CloudWatch, SNS |
| Infrastructure as Code | Terraform |
| CI | GitHub Actions, pytest |

## Repository structure

```text
aws-serverless-image-pipeline/
├── .github/workflows/ci.yml
├── src/handler.py
├── terraform/
│   ├── main.tf
│   ├── variables.tf
│   ├── outputs.tf
│   └── terraform.tfvars.example
├── scripts/build.sh
├── tests/test_handler.py
├── docs/architecture.md
├── docs/deployment.md
├── requirements.txt
├── requirements-dev.txt
├── .gitignore
└── README.md
```

## Run locally (no AWS account required)

```bash
python -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements-dev.txt
python -m pytest -q
```

The tests mock AWS clients, so they do not create or modify any cloud resources. On Windows use `.venv\Scripts\activate` instead of the activation command above.

## Deployment overview

See [deployment guide](docs/deployment.md) for prerequisites, package creation, infrastructure planning, verification and cleanup. Deploy only to an AWS account you are authorized to use, with billing controls configured. Resources may incur charges; GitHub Actions does not apply Terraform.

## Failure handling and limitations

Lambda rejects unsupported or invalid images and enforces file-size and pixel limits. Non-image file extensions are ignored. S3 and asynchronous Lambda events can be delivered more than once: deterministic output keys and a consistent DynamoDB lookup reduce duplicate processing, but concurrent events can still race. Production hardening should use conditional writes or a durable idempotency mechanism, a dead-letter destination, stricter retention and independent backups. AWS end-to-end behavior is not yet tested.

## Tests

| Scenario | Local result |
|---|---|
| Resize image while preserving aspect ratio | Pass |
| Reject invalid image data | Pass |
| Decode object key, read version and store output + metadata | Pass |
| Skip previously completed event | Pass |
| Ignore non-image file extension | Pass |

## Portfolio learning goals

Practice event-driven AWS architecture, least-privilege IAM, infrastructure automation, serverless observability, object lifecycle and retry behavior. See [architecture notes](docs/architecture.md) for design trade-offs.

---
Portfolio project prepared for Adil Mansoori. Starter implementation, not a production deployment.
