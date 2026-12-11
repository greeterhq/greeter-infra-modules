module "kms_key" {
  source = "../../modules/kms-key"

  region      = "eu-west-2"
  account_id  = "123456789012"
  description = "greeter-http CMK for logs and Lambda env var encryption."
}

output "key_arn" {
  description = "ARN of the example key."
  value       = module.kms_key.key_arn
}
