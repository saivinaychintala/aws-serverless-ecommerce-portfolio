# Optional architecture extensions

The default project does not create these services. This guide records how to add them in a separate Terraform module or root with each extension disabled by default and separately reviewed before any apply. The $0 local demo does not need these components.

| Extension | Possible portfolio use | Guardrails before enabling |
|---|---|---|
| Amazon OpenSearch Service | Full-text product search, replacing the category-only DynamoDB query | Model minimum capacity and data transfer; index only seeded catalog data; provide an explicit destroy path. |
| Aurora Serverless | Relational order and inventory model | Review VPC, subnet, secret, connection, scaling, backup, and minimum-capacity costs; keep mock payment only. |
| AWS Fargate | Run a containerized worker for comparison with Lambda | Use a desired count of zero outside a demo, set CPU and memory limits, and include a teardown flow for service, cluster, load balancer, and networking. |
| AWS WAF | Add managed and rate-based rules to CloudFront | Review rule and request charges, configure CloudFront-scope resources through `us-east-1`, and test false positives before enforcement. |

Do not add an extension's resources to the default apply path. Add per-extension variables defaulting to `false`, document its expected billing model, and ensure the destroy flow removes every associated resource. Recheck current AWS pricing and regional support before implementing an extension.
