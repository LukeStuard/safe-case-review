# ─── Frontend hosting ────────────────────────────────────────────────────────
# Private S3 bucket, served only through CloudFront (Origin Access Control).
# The React build is uploaded by scripts/deploy-web.ps1; Terraform owns the
# infrastructure and config.json.

resource "aws_s3_bucket" "web" {
  #checkov:skip=CKV_AWS_145:SSE-S3 (AES-256) encryption by default; SSE-KMS adds per-request KMS cost
  #checkov:skip=CKV_AWS_144:Single-region demo; cross-region replication doubles storage cost
  #checkov:skip=CKV_AWS_18:Server access logs need a separate log bucket; out of scope for the demo
  #checkov:skip=CKV2_AWS_62:No consumers for S3 event notifications in this design
  bucket        = "${var.project_name}-web-${local.account_id}"
  force_destroy = true
}

# Versioning lets a bad deploy be rolled back; old builds expire after a week.
resource "aws_s3_bucket_versioning" "web" {
  bucket = aws_s3_bucket.web.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "web" {
  bucket = aws_s3_bucket.web.id

  rule {
    id     = "expire-old-builds"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 7
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }

  depends_on = [aws_s3_bucket_versioning.web]
}

resource "aws_s3_bucket_ownership_controls" "web" {
  bucket = aws_s3_bucket.web.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "web" {
  bucket = aws_s3_bucket.web.id

  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

resource "aws_cloudfront_origin_access_control" "web" {
  name                              = "${var.project_name}-web"
  description                       = "CloudFront access to the private web bucket"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

data "aws_cloudfront_cache_policy" "optimized" {
  name = "Managed-CachingOptimized"
}

# Security headers, including a Content Security Policy that only lets the
# page talk to itself, the Lambda function URLs, and the Cognito domain.
resource "aws_cloudfront_response_headers_policy" "web" {
  #checkov:skip=CKV_AWS_259:HSTS is set for a year with includeSubDomains; preload doesn't apply to a shared cloudfront.net hostname
  name = "${var.project_name}-web-security"

  security_headers_config {
    content_security_policy {
      override = true
      content_security_policy = join("; ", [
        "default-src 'self'",
        "script-src 'self'",
        "style-src 'self'",
        "img-src 'self' data:",
        "connect-src 'self' https://*.lambda-url.${var.region}.on.aws https://${aws_cognito_user_pool_domain.main.domain}.auth.${var.region}.amazoncognito.com",
        "object-src 'none'",
        "base-uri 'self'",
        "form-action 'self'",
        "frame-ancestors 'none'",
      ])
    }

    content_type_options {
      override = true
    }

    frame_options {
      frame_option = "DENY"
      override     = true
    }

    referrer_policy {
      referrer_policy = "strict-origin-when-cross-origin"
      override        = true
    }

    strict_transport_security {
      access_control_max_age_sec = 31536000
      include_subdomains         = true
      override                   = true
    }
  }
}

resource "aws_cloudfront_distribution" "web" {
  #checkov:skip=CKV2_AWS_42:Uses the default *.cloudfront.net certificate; a custom domain is optional for the demo
  #checkov:skip=CKV_AWS_174:The default certificate can't set a minimum TLS version; a custom domain certificate would use TLSv1.2_2021
  #checkov:skip=CKV_AWS_68:AWS WAF costs at least $5/month; the API verifies every token and the site is static
  #checkov:skip=CKV2_AWS_47:No WAF (see CKV_AWS_68)
  #checkov:skip=CKV_AWS_86:CloudFront standard logs need a log bucket; out of scope for the demo
  #checkov:skip=CKV_AWS_310:Single S3 origin; failover adds a second bucket and replication
  #checkov:skip=CKV_AWS_374:No geographic restriction needed for a public demo
  enabled             = true
  comment             = "${var.project_name} frontend"
  default_root_object = "index.html"
  price_class         = "PriceClass_100" # North America and Europe edges only
  http_version        = "http2and3"

  origin {
    origin_id                = "web-bucket"
    domain_name              = aws_s3_bucket.web.bucket_regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.web.id
  }

  default_cache_behavior {
    target_origin_id           = "web-bucket"
    viewer_protocol_policy     = "redirect-to-https"
    allowed_methods            = ["GET", "HEAD"]
    cached_methods             = ["GET", "HEAD"]
    compress                   = true
    cache_policy_id            = data.aws_cloudfront_cache_policy.optimized.id
    response_headers_policy_id = aws_cloudfront_response_headers_policy.web.id
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }
}

# Only this distribution may read the bucket.
data "aws_iam_policy_document" "web_bucket" {
  statement {
    sid       = "CloudFrontRead"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.web.arn}/*"]

    principals {
      type        = "Service"
      identifiers = ["cloudfront.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "AWS:SourceArn"
      values   = [aws_cloudfront_distribution.web.arn]
    }
  }

  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    resources = [
      aws_s3_bucket.web.arn,
      "${aws_s3_bucket.web.arn}/*",
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "web" {
  bucket = aws_s3_bucket.web.id
  policy = data.aws_iam_policy_document.web_bucket.json

  depends_on = [aws_s3_bucket_public_access_block.web]
}

# Runtime config for the React app. Served with no-cache so changes show up
# without a CloudFront invalidation.
resource "aws_s3_object" "web_config" {
  bucket        = aws_s3_bucket.web.id
  key           = "config.json"
  content_type  = "application/json"
  cache_control = "no-cache"

  content = jsonencode({
    region     = var.region
    userPoolId = aws_cognito_user_pool.main.id
    clientId   = aws_cognito_user_pool_client.web.id
    authDomain = "https://${aws_cognito_user_pool_domain.main.domain}.auth.${var.region}.amazoncognito.com"
    api = {
      submitCase = aws_lambda_function_url.submit_case.function_url
      listCases  = aws_lambda_function_url.list_cases.function_url
      decideCase = aws_lambda_function_url.decide_case.function_url
    }
  })
}

locals {
  web_origin = "https://${aws_cloudfront_distribution.web.domain_name}"
}
