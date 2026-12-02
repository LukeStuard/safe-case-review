# ADR 001: Terraform over AWS CDK

**Status:** Accepted (December 2026)

## Context

Safe Case Review needs infrastructure as code for about a dozen AWS services: Cognito, Lambda, Step Functions, DynamoDB, S3, EventBridge, SQS, SES, CloudWatch, and CloudFront. The two realistic options were Terraform and the AWS CDK (TypeScript).

Both produce the same AWS resources. The choice is about what each tool makes visible, what it hides, and what carries over to other work.

## Decision

Use Terraform with the AWS provider, state in S3 with native lock files.

## Reasons

1. **IAM is explicit.** This project is about least privilege. In Terraform every policy is written out and reviewable in the repo. CDK's `grant*()` methods are convenient but generate policies a reader never sees.
2. **One tool across platforms.** My other systems run on Salesforce, Microsoft 365 / Entra ID, Google Workspace, and Cloudflare. Terraform has providers for all of them; CDK is AWS-only.
3. **Readable change review.** `terraform plan` shows every create, change, and destroy before anything happens.

## What CDK would have done better

- **Less code.** L2 constructs bundle TypeScript Lambdas (`NodejsFunction`) and build Step Functions definitions from typed objects. In Terraform, Lambdas need a separate esbuild step and the workflow is an Amazon States Language JSON template.
- **No state to manage.** CloudFormation tracks deployed resources and rolls back failed deploys automatically.
- **Single language.** Infrastructure and application code would both be TypeScript.

## When I would choose CDK instead

An AWS-only team that already writes TypeScript, where speed of iteration matters more than cross-platform consistency, and where CloudFormation's managed state and rollback are worth the slower deploys.

## Consequences

- A bootstrap script (`scripts/bootstrap-state.ps1`) creates the state bucket outside Terraform.
- Lambda code is bundled with esbuild before `terraform apply`.
- The Step Functions definition lives in a JSON template rendered with `templatefile()`.
- Cognito's default sender (`no-reply@verificationemail.com`) is silently dropped by UCR mail; demo users are created without invite emails
- Demo password lives in SSM Parameter Store (`/safe-case-review/demo-password`); `scripts\reset-demo-password.ps1 -Copy` copies it
- On PowerShell 7, pass JSON to the AWS CLI with single quotes and no backslash escapes