# One IAM role that GitHub Actions assumes through the account's existing OIDC
# provider (never created here), and one inline policy holding its permissions.
# The role has no managed-policy attachments.

locals {
  # A string for one subject (as IAM stores it), a sorted list for several. The
  # conditional runs on JSON text because its branches differ in type.
  sub_condition = jsondecode(length(var.subjects) == 1 ? jsonencode(one(var.subjects)) : jsonencode(sort(var.subjects)))
}

resource "aws_iam_role" "this" {
  name                 = var.role_name
  path                 = var.path
  description          = var.description
  max_session_duration = var.max_session_duration
  permissions_boundary = var.permissions_boundary_arn
  tags                 = var.tags

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Principal = { Federated = var.oidc_provider_arn }
        Action    = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringEquals = {
            "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
            "token.actions.githubusercontent.com:sub" = local.sub_condition
          }
        }
      },
    ]
  })
}

resource "aws_iam_role_policy" "this" {
  name   = var.policy_name
  role   = aws_iam_role.this.id
  policy = var.policy_json
}
