# Checkov exception rationale

The CI scan runs against all Terraform roots. Inline Checkov skips are limited to controls that conflict with the temporary, seeded, no-customer-data scope or require an opt-in service. Revisit these choices before any production use.

| Checkov controls | Demo decision | Production follow-up |
|---|---|---|
| `CKV_AWS_119`, `CKV_AWS_28` | DynamoDB uses service-side encryption with AWS-owned keys; point-in-time recovery is off for disposable demo data. | Use customer-managed keys and recovery/backup policies. |
| `CKV_AWS_158`, `CKV_AWS_338` | CloudWatch encrypts data at rest; logs expire after seven days to bound retention and storage. | Choose CMKs and retention to meet audit, incident response, and privacy requirements. |
| `CKV_AWS_116`, `CKV_AWS_117`, `CKV_AWS_173`, `CKV_AWS_272`, `CKV_AWS_50` | Retries and dead-letter handling live at each event source; functions do not need a VPC, contain no secrets, and omit code signing and X-Ray to keep the demo simple. | Add signed artifacts, trace sampling, VPC/endpoints where required, and integration-specific failure handling. |
| `CKV_AWS_18`, `CKV_AWS_144`, `CKV_AWS_145` | Temporary buckets use SSE-S3 and omit access logging and cross-region replication to avoid additional retained data and cost. | Define logging, KMS, and replication according to data classification and recovery objectives. |
| `CKV2_AWS_62` | State and static asset buckets have no event-driven consumer. | Add notifications only when a real workflow needs them. |
| `CKV2_AWS_42`, `CKV_AWS_174`, `CKV_AWS_259` | The distribution uses the CloudFront hostname and AWS-managed default certificate; HSTS is set for one year with subdomains, but preload is not advertised without a customer-owned domain. | Use a custom certificate, explicit viewer TLS policy, and consider HSTS preload after validating a custom domain. |
| `CKV2_AWS_47`, `CKV_AWS_68` | WAF is an opt-in extension, not part of the no-cost local mode. | Add and tune WAF rules with a separate cost review. |
| `CKV_AWS_86`, `CKV_AWS_310`, `CKV_AWS_374` | CloudFront access logs, origin failover, and geography restrictions are outside this small, globally viewable demo. API logs omit source IPs. | Revisit traffic logging, resilience, and access policy for the target deployment. |

The stack still includes encryption in transit for CloudFront and a TLS-only S3 backend policy, private S3 access through OAC, public access blocks, scoped IAM roles, a concurrency cap of two per Lambda, and short log retention.
