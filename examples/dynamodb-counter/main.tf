module "counter" {
  source = "../../modules/dynamodb-counter"

  table_name = "greeter-http-dev-GreetingsTable-EXAMPLE"
  tags = {
    service = "greeter-http"
  }
}

output "table_name" {
  description = "Name of the example table."
  value       = module.counter.table_name
}
