# ─── Documents bucket ────────────────────────────────────────────────────────
# Supporting documents (offer letters, etc.) and generated approval PDFs.
# Private; browsers upload and download only through short-lived presigned URLs.

resource "aws_s3_bucket" "documents" {
  #checkov:skip=CKV_AWS_145:SSE-S3 (AES-256) encryption by default; SSE-KMS adds per-request KMS cost
  #checkov:skip=CKV_AWS_144:Single-region demo; cross-region replication doubles storage cost
  #checkov:skip=CKV_AWS_18:Server access logs need a separate log bucket; out of scope for the demo
  #checkov:skip=CKV2_AWS_62:No consumers for S3 event notifications in this design
  bucket = local.documents_bucket_name

  # Synthetic demo data only, so `terraform destroy` may empty it.
  force_destroy = true
}

resource "aws_s3_bucket_ownership_controls" "documents" {
  bucket = aws_s3_bucket.documents.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "documents" {
  bucket = aws_s3_bucket.documents.id

  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "documents" {
  bucket = aws_s3_bucket.documents.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "documents" {
  bucket = aws_s3_bucket.documents.id

  rule {
    id     = "expire-old-versions"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 7
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }

  depends_on = [aws_s3_bucket_versioning.documents]
}

resource "aws_s3_bucket_policy" "documents" {
  bucket = aws_s3_bucket.documents.id
  policy = data.aws_iam_policy_document.documents_bucket.json

  depends_on = [aws_s3_bucket_public_access_block.documents]
}

data "aws_iam_policy_document" "documents_bucket" {
  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    resources = [
      aws_s3_bucket.documents.arn,
      "${aws_s3_bucket.documents.arn}/*",
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

# ─── Audit bucket ────────────────────────────────────────────────────────────
# Append-only audit trail: one JSON object per state change, written by the
# workflow. Object Lock in COMPLIANCE mode means no one, root included, can
# overwrite or delete a record version until its retention ends.

resource "aws_s3_bucket" "audit" {
  #checkov:skip=CKV_AWS_145:SSE-S3 (AES-256) encryption by default; SSE-KMS adds per-request KMS cost
  #checkov:skip=CKV_AWS_144:Single-region demo; cross-region replication doubles storage cost
  #checkov:skip=CKV_AWS_18:Server access logs need a separate log bucket; out of scope for the demo
  #checkov:skip=CKV2_AWS_62:No consumers for S3 event notifications in this design
  bucket = local.audit_bucket_name

  # Locked versions can't be force-deleted anyway; keep destroy honest.
  force_destroy = false
}

resource "aws_s3_bucket_ownership_controls" "audit" {
  bucket = aws_s3_bucket.audit.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "audit" {
  bucket = aws_s3_bucket.audit.id

  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

# Object Lock requires versioning.
resource "aws_s3_bucket_versioning" "audit" {
  bucket = aws_s3_bucket.audit.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_object_lock_configuration" "audit" {
  bucket = aws_s3_bucket.audit.id

  rule {
    default_retention {
      mode = "COMPLIANCE"
      days = var.audit_retention_days
    }
  }

  depends_on = [aws_s3_bucket_versioning.audit]
}

# Demo cleanup: a day after retention ends, hide current records, then
# permanently remove the (now unlocked) versions a day later.
resource "aws_s3_bucket_lifecycle_configuration" "audit" {
  bucket = aws_s3_bucket.audit.id

  rule {
    id     = "expire-after-retention"
    status = "Enabled"

    filter {}

    expiration {
      days = var.audit_retention_days + 1
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }

    noncurrent_version_expiration {
      noncurrent_days = 1
    }
  }

  depends_on = [aws_s3_bucket_versioning.audit]
}

resource "aws_s3_bucket_policy" "audit" {
  bucket = aws_s3_bucket.audit.id
  policy = data.aws_iam_policy_document.audit_bucket.json

  depends_on = [aws_s3_bucket_public_access_block.audit]
}

data "aws_iam_policy_document" "audit_bucket" {
  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    resources = [
      aws_s3_bucket.audit.arn,
      "${aws_s3_bucket.audit.arn}/*",
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }

  # Belt and braces on top of Object Lock: no principal may delete records
  # or loosen retention. (Lifecycle expiration isn't subject to bucket policy,
  # so demo cleanup still works.)
  statement {
    sid    = "DenyDeleteAndRetentionChanges"
    effect = "Deny"
    actions = [
      "s3:DeleteObject",
      "s3:DeleteObjectVersion",
      "s3:PutObjectRetention",
      "s3:BypassGovernanceRetention",
      "s3:PutObjectLegalHold",
    ]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    resources = ["${aws_s3_bucket.audit.arn}/*"]
  }

  # Only the write-audit function may add records. Everyone else, admins
  # included, is read-only here.
  statement {
    sid     = "OnlyAuditWriterMayWrite"
    effect  = "Deny"
    actions = ["s3:PutObject"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    resources = ["${aws_s3_bucket.audit.arn}/*"]

    condition {
      test     = "ArnNotEquals"
      variable = "aws:PrincipalArn"
      values   = [module.write_audit.role_arn]
    }
  }
}
