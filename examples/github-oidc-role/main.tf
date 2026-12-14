# Reproduces greeter-http's SLO report role, as captured in
# docs/inventory/slo-report-role*.json (trust and permissions policies identical
# to greeter-http/infra/slo-report-trust-policy.json and slo-report-policy.json).
module "slo_report_role" {
  source = "../../modules/github-oidc-role"

  role_name         = "greeter-http-slo-report"
  oidc_provider_arn = "arn:aws:iam::757721680185:oidc-provider/token.actions.githubusercontent.com"
  subjects          = ["repo:greeterhq@343557488/greeter-http@1411751625:ref:refs/heads/main"]
  policy_name       = "greeter-http-slo-report"

  policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ReadSloMetrics"
        Effect   = "Allow"
        Action   = ["cloudwatch:GetMetricData"]
        Resource = "*"
      },
    ]
  })
}

output "role_arn" {
  description = "ARN of the SLO report role."
  value       = module.slo_report_role.role_arn
}
