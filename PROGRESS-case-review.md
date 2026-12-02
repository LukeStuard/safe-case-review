# Safe Case Review: progress

## Decisions (Dec 2, 2026)

- Rebuild of the university portal's CPT approval workflow on AWS, synthetic data only
- Terraform (not CDK); see docs/adr-001-terraform-over-cdk.md
- Region us-west-2; single AWS account "Experiment Zone" (production would use a separate workload account)
- Zero cost target: always-free services only; API via Lambda function URLs (no API Gateway); Identity Center single-Region instance with AWS owned key (no KMS charge)
- Minimal real frontend pages (student apply/status, staff review queue)
- A later, separate CDK project (Safe Sync) is planned after this one ships

## Account setup (done Dec 2)

- Root: MFA on, no access keys; expired card replaced
- Budget: zero-spend-alert (emails on first $0.01)
- IAM Identity Center (us-west-2, org instance, single-Region): user `luke`, AdministratorAccess permission set, 8h sessions
- Access portal: https://d-926630a8ea.awsapps.com/start
- CLI profile: `experiment-zone` (`$env:AWS_PROFILE = "experiment-zone"`; renew with `aws sso login`)

## Phases

- [x] 0. Bootstrap: state bucket, repo skeleton, ADR 001, README stub
- [ ] 1. Storage: DynamoDB, documents bucket, audit bucket (Object Lock)
- [ ] 2. Identity: Cognito pool, groups, synthetic users
- [ ] 3. Workflow: Step Functions + submit/decision/PDF Lambdas
- [ ] 4. Frontend: CloudFront pages wired to function URLs
- [ ] 5. Sync: EventBridge, SQS, DLQ, alarm, redrive demo
- [ ] 6. Hardening and publish: IAM review, checkov, diagram, README, LinkedIn post

## Gotchas

- PowerShell splits `-backend-config=backend.hcl` at the dot; quote it: `terraform init "-backend-config=backend.hcl"`
- Terraform's AWS SDK needs the `sso_session` name in `~/.aws/config` to match an `[sso-session ...]` header exactly (no spaces)