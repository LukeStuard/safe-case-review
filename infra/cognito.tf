# ─── User pool ───────────────────────────────────────────────────────────────
# Essentials tier: managed login pages, passkeys, TOTP MFA. Free up to
# 10,000 monthly active users (Lite and Essentials share that allowance).
#
# No self sign-up: accounts are created by an admin, the way the real portal
# provisions users from the student information system.

resource "aws_cognito_user_pool" "main" {
  name           = var.project_name
  user_pool_tier = "ESSENTIALS"

  username_attributes      = ["email"]
  auto_verified_attributes = ["email"]

  admin_create_user_config {
    allow_admin_create_user_only = true
  }

  password_policy {
    minimum_length                   = 12
    require_lowercase                = true
    require_uppercase                = true
    require_numbers                  = true
    require_symbols                  = true
    temporary_password_validity_days = 3
  }

  mfa_configuration = "OPTIONAL"

  software_token_mfa_configuration {
    enabled = true
  }

  account_recovery_setting {
    recovery_mechanism {
      name     = "verified_email"
      priority = 1
    }
  }

  # Cognito's built-in sender (capped at 50 emails/day) is enough for a demo
  # and needs no SES setup.
  email_configuration {
    email_sending_account = "COGNITO_DEFAULT"
  }

  # Demo pool; production would set ACTIVE.
  deletion_protection = "INACTIVE"
}

# ─── Groups ──────────────────────────────────────────────────────────────────
# Group membership arrives in tokens as the `cognito:groups` claim; the API
# Lambdas authorize on it.

resource "aws_cognito_user_group" "staff" {
  name         = "staff"
  user_pool_id = aws_cognito_user_pool.main.id
  description  = "Reviewers who approve or deny cases"
  precedence   = 1
}

resource "aws_cognito_user_group" "student" {
  name         = "student"
  user_pool_id = aws_cognito_user_pool.main.id
  description  = "Applicants who submit and track their own cases"
  precedence   = 2
}

# ─── App client (browser) ────────────────────────────────────────────────────
# Public client for the single-page frontend: authorization code flow with
# PKCE, no client secret (a browser can't keep one).

resource "aws_cognito_user_pool_client" "web" {
  name         = "${var.project_name}-web"
  user_pool_id = aws_cognito_user_pool.main.id

  generate_secret = false

  allowed_oauth_flows_user_pool_client = true
  allowed_oauth_flows                  = ["code"]
  allowed_oauth_scopes                 = ["openid", "email", "profile"]
  supported_identity_providers         = ["COGNITO"]

  # Local dev URLs plus the CloudFront site.
  callback_urls = concat(var.auth_callback_urls, ["${local.web_origin}/"])
  logout_urls   = concat(var.auth_logout_urls, ["${local.web_origin}/"])

  # ADMIN_USER_PASSWORD_AUTH lets scripts sign in demo users for testing.
  # It's server-side only: the caller needs AWS credentials with
  # cognito-idp:AdminInitiateAuth, so a browser can't use it.
  explicit_auth_flows = [
    "ALLOW_USER_SRP_AUTH",
    "ALLOW_REFRESH_TOKEN_AUTH",
    "ALLOW_ADMIN_USER_PASSWORD_AUTH",
  ]

  prevent_user_existence_errors = "ENABLED"
  enable_token_revocation       = true

  access_token_validity  = 60
  id_token_validity      = 60
  refresh_token_validity = 1

  token_validity_units {
    access_token  = "minutes"
    id_token      = "minutes"
    refresh_token = "days"
  }
}

# ─── Managed login ───────────────────────────────────────────────────────────

resource "aws_cognito_user_pool_domain" "main" {
  # Prefix domains must be unique per region, so include the account ID.
  domain                = "${var.project_name}-${local.account_id}"
  user_pool_id          = aws_cognito_user_pool.main.id
  managed_login_version = 2
}

# Managed login (version 2) shows a page per app client only once that
# client has a branding style. Cognito's defaults are fine for now.
resource "aws_cognito_managed_login_branding" "web" {
  client_id    = aws_cognito_user_pool_client.web.id
  user_pool_id = aws_cognito_user_pool.main.id

  use_cognito_provided_values = true
}
