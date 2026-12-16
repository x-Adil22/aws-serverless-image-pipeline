# Architecture and design decisions

1. An authorized client uploads an image under `uploads/` in a private, versioned S3 bucket.
2. S3 sends an ObjectCreated event to Lambda. The resource-based policy limits invocation to the source bucket and AWS account.
3. Lambda reads the event's object version, validates input size and format, then generates a JPEG thumbnail. It writes to a separate private output bucket, avoiding notification loops.
4. DynamoDB stores the source version, output key, and sizes, keyed by a SHA-256 event identifier. Completed events are skipped; concurrency can still cause duplicate writes.
5. CloudWatch receives Lambda logs and error metrics. A threshold alarm publishes to SNS; the optional email subscription must be confirmed.

## Security and recovery

- Scope IAM actions to the specific input/output prefixes, metadata table and log group.
- Block all public bucket access, use server-side encryption and do not commit AWS secrets or Terraform state.
- Versioned originals allow rollback after accidental overwrite; versioning does not protect against a sufficiently privileged actor deleting all versions. Independent backups, retention policies and disaster-recovery drills are future work.
- Use authenticated upload clients only. Validate file types and sizes and avoid exposing sensitive image content in logs.

## Trade-offs

Direct S3-to-Lambda avoids queue infrastructure but offers less control over retries and backpressure than a queue-based design. DynamoDB on-demand capacity avoids provisioning throughput, while deterministic output keys simplify duplicate handling. A production solution should add SQS or a failure destination, conditional idempotency, integration tests, cost alarms, and lifecycle policies based on retention requirements.
