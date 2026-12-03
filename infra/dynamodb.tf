# Single-table design for cases and their review history.
#
#   pk              sk                  item
#   CASE#<id>       META                the application (status, student, course, employer...)
#   CASE#<id>       EVENT#<iso-ts>      one row per state change (submitted, approved, denied...)
#
# GSI1 (staff queue):    gsi1pk = STATUS#<status>    gsi1sk = <submitted-at>
# GSI2 (student view):   gsi2pk = STUDENT#<user-id>  gsi2sk = <submitted-at>
#
# Provisioned capacity (not on-demand) on purpose: 5 RCU/WCU on the table and
# each index totals 15 of each, inside the 25 RCU / 25 WCU always-free allowance.
# On-demand would bill per request.

resource "aws_dynamodb_table" "cases" {
  #checkov:skip=CKV2_AWS_16:Fixed capacity on purpose, sized to stay inside the always-free 25 RCU/WCU
  #checkov:skip=CKV_AWS_119:Encrypted at rest with an AWS owned key; a customer managed key costs $1/month
  #checkov:skip=CKV_AWS_28:Point-in-time recovery bills per GB-month; production would enable it
  name           = "${var.project_name}-cases"
  billing_mode   = "PROVISIONED"
  read_capacity  = 5
  write_capacity = 5

  hash_key  = "pk"
  range_key = "sk"

  attribute {
    name = "pk"
    type = "S"
  }

  attribute {
    name = "sk"
    type = "S"
  }

  attribute {
    name = "gsi1pk"
    type = "S"
  }

  attribute {
    name = "gsi1sk"
    type = "S"
  }

  attribute {
    name = "gsi2pk"
    type = "S"
  }

  attribute {
    name = "gsi2sk"
    type = "S"
  }

  global_secondary_index {
    name            = "gsi1-status"
    projection_type = "ALL"
    read_capacity   = 5
    write_capacity  = 5

    key_schema {
      attribute_name = "gsi1pk"
      key_type       = "HASH"
    }

    key_schema {
      attribute_name = "gsi1sk"
      key_type       = "RANGE"
    }
  }

  global_secondary_index {
    name            = "gsi2-student"
    projection_type = "ALL"
    read_capacity   = 5
    write_capacity  = 5

    key_schema {
      attribute_name = "gsi2pk"
      key_type       = "HASH"
    }

    key_schema {
      attribute_name = "gsi2sk"
      key_type       = "RANGE"
    }
  }

  # Encrypted at rest with an AWS owned key by default (no KMS charge).
  # Point-in-time recovery is off: it bills per GB-month. Production would turn it on.
}
