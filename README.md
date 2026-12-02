# Safe Case Review

A serverless approval workflow on AWS for sensitive student cases, rebuilt from a production system I run at a graduate business school: Curricular Practical Training (CPT) applications, where international students request work authorization and staff approve or deny.

The "safe" part: least-privilege IAM per function, an append-only audit trail that can't be edited or deleted, and a retry-safe sync to the student information system.

**Status:** in progress. All data is synthetic.

## Architecture (planned)

| Concern | Service |
| --- | --- |
| Sign-in and roles | Amazon Cognito (student, staff groups) |
| API | AWS Lambda function URLs with JWT verification |
| Approval workflow | AWS Step Functions (wait for staff decision via task token) |
| Records | Amazon DynamoDB |
| Documents | Amazon S3 with presigned uploads |
| Audit log | Amazon S3 with Object Lock |
| SIS sync | Amazon EventBridge, Amazon SQS, dead-letter queue |
| Email | Amazon SES |
| Alerts | Amazon CloudWatch, Amazon SNS |
| Frontend | Amazon S3 + Amazon CloudFront |
| Infrastructure as code | Terraform ([why not CDK](docs/adr-001-terraform-over-cdk.md)) |

## Setup

Prerequisites: AWS CLI v2 with an IAM Identity Center profile, Terraform 1.11+.

```powershell
$env:AWS_PROFILE = "<your-sso-profile>"
.\scripts\bootstrap-state.ps1
cd infra
terraform init "-backend-config=backend.hcl"
terraform plan
```
