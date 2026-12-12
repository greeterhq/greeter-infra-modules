# A Lambda function behind an HTTP API, matching GreeterFunction, its role, its
# log groups, HttpApi, its $default stage and the invoke permission in the
# greeter-http template (design D1). Tracing, environment-variable encryption
# and log-group encryption are always on and have no input.

locals {
  function_tags = merge(var.tags, var.function_tags)
  api_tags      = merge(var.tags, var.api_tags)

  # Narrowest source ARN one permission statement can hold (design D3): the one
  # route when there is one, with ANY and each {param} segment written as *, as
  # SAM does; otherwise every stage, method and path of this API.
  single_route_method = length(var.routes) == 1 ? split(" ", var.routes[0])[0] : ""
  single_route_path   = length(var.routes) == 1 ? split(" ", var.routes[0])[1] : ""
  source_arn_suffix = (
    length(var.routes) == 1
    ? "*/${local.single_route_method == "ANY" ? "*" : local.single_route_method}${replace(local.single_route_path, "/\\{[^}/]+\\}/", "*")}"
    : "*/*"
  )
}

resource "aws_iam_role" "this" {
  name = var.role_name
  tags = local.function_tags

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Action    = ["sts:AssumeRole"]
        Principal = { Service = ["lambda.amazonaws.com"] }
      },
    ]
  })
}

resource "aws_iam_role_policy" "data" {
  name = var.data_policy_name
  role = aws_iam_role.this.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["dynamodb:GetItem", "dynamodb:PutItem", "dynamodb:UpdateItem"]
        Resource = var.table_arn
      },
      {
        Effect   = "Allow"
        Action   = ["kms:Decrypt"]
        Resource = var.kms_key_arn
      },
    ]
  })
}

resource "aws_iam_role_policy" "tracing" {
  name = var.tracing_policy_name
  role = aws_iam_role.this.name

  # The X-Ray write actions support no resource types, so "*" is the narrowest
  # resource (allowlisted in policy/iam.rego).
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["xray:PutTraceSegments", "xray:PutSpans", "xray:PutSpansForIndexing"]
        Resource = "*"
      },
    ]
  })
}

resource "aws_iam_role_policy_attachment" "managed" {
  for_each = toset(var.managed_policy_arns)

  role       = aws_iam_role.this.name
  policy_arn = each.value
}

resource "aws_cloudwatch_log_group" "function" {
  #checkov:skip=CKV_AWS_338:14-day retention matches the live log groups; the logs hold request metadata, not records that need a year's retention
  name              = "/aws/lambda/${var.function_name}"
  retention_in_days = var.retention_in_days
  kms_key_id        = var.kms_key_arn
  tags              = var.tags
}

resource "aws_lambda_function" "this" {
  #checkov:skip=CKV_AWS_117:Not in a VPC by design: the function only calls DynamoDB over the public AWS endpoint, and a VPC adds cold-start latency and NAT cost with no security gain
  #checkov:skip=CKV_AWS_116:No DLQ: API Gateway invokes the function synchronously, DLQs apply only to async invocations, and failures return to the caller as HTTP 5xx
  #checkov:skip=CKV_AWS_272:No code signing: the live function has no code-signing config and the SAM build produces unsigned packages
  #checkov:skip=CKV_AWS_115:No reserved concurrency: backpressure is the API Gateway stage throttle, a deliberate design choice
  function_name    = var.function_name
  role             = aws_iam_role.this.arn
  handler          = var.handler
  runtime          = var.runtime
  timeout          = var.timeout
  memory_size      = var.memory_size
  layers           = var.layers
  filename         = var.filename
  source_code_hash = var.source_code_hash
  kms_key_arn      = var.kms_key_arn
  tags             = local.function_tags

  tracing_config {
    mode = "Active"
  }

  dynamic "environment" {
    for_each = length(var.environment_variables) > 0 ? [var.environment_variables] : []
    content {
      variables = environment.value
    }
  }

  # Lambda would otherwise create an unencrypted log group of the same name on
  # first invocation, and needs the managed policies to write to it.
  depends_on = [
    aws_cloudwatch_log_group.function,
    aws_iam_role_policy_attachment.managed,
  ]
}

resource "aws_cloudwatch_log_group" "access" {
  #checkov:skip=CKV_AWS_338:14-day retention matches the live log groups; the logs hold request metadata, not records that need a year's retention
  name              = var.access_log_group_name
  retention_in_days = var.retention_in_days
  kms_key_id        = var.kms_key_arn
  tags              = var.tags
}

resource "aws_apigatewayv2_api" "this" {
  name          = var.api_name
  protocol_type = "HTTP"
  tags          = local.api_tags
}

resource "aws_apigatewayv2_integration" "this" {
  for_each = toset(var.routes)

  api_id                 = aws_apigatewayv2_api.this.id
  integration_type       = "AWS_PROXY"
  integration_method     = "POST"
  integration_uri        = aws_lambda_function.this.invoke_arn
  payload_format_version = "2.0"
}

resource "aws_apigatewayv2_route" "this" {
  #checkov:skip=CKV_AWS_309:Public greeting endpoint: the live route has no authorizer, and abuse is limited by stage throttling
  for_each = toset(var.routes)

  api_id             = aws_apigatewayv2_api.this.id
  route_key          = each.value
  target             = "integrations/${aws_apigatewayv2_integration.this[each.key].id}"
  authorization_type = "NONE"
}

resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.this.id
  name        = "$default"
  auto_deploy = true
  tags        = local.api_tags

  default_route_settings {
    throttling_burst_limit = var.throttle_burst
    throttling_rate_limit  = var.throttle_rate
  }

  access_log_settings {
    destination_arn = aws_cloudwatch_log_group.access.arn
    format          = var.access_log_format
  }
}

resource "aws_lambda_permission" "api" {
  statement_id  = var.statement_id
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.this.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "arn:aws:execute-api:${var.region}:${var.account_id}:${aws_apigatewayv2_api.this.id}/${local.source_arn_suffix}"
}
