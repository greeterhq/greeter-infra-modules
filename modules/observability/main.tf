# The paging topic, the alarms, the SLO dashboard and the health canary of
# greeter-http, as the SAM template defines them (docs/inventory/). Every physical
# name is an input. Encryption of the topic and the artifacts bucket has no input
# that turns it off.

locals {
  namespace = "greeterHQ/greeter-http"
  service   = "greeter-http"

  # SAM passes Ref EncryptionKey to the topic, which is the key ID, not the ARN.
  kms_key_id     = element(split("/", var.kms_key_arn), 1)
  bucket_arn     = "arn:aws:s3:::${var.bucket_name}"
  log_group_arn  = "arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/lambda/cwsyn-*"
  dashboard_name = coalesce(var.dashboard_name, "${var.stack_name}-slo")

  window_seconds = {
    fast_long  = var.fast_burn_long_period
    fast_short = var.fast_burn_short_period
    slow_long  = var.slow_burn_long_period
    slow_short = var.slow_burn_short_period
  }

  # "1h", "5m" and "1 hour", "5 minutes" for a period in seconds.
  window_label = {
    for key, seconds in local.window_seconds :
    key => seconds % 3600 == 0 ? "${seconds / 3600}h" : "${seconds / 60}m"
  }
  window_text = {
    for key, seconds in local.window_seconds :
    key => seconds % 3600 == 0 ? "${seconds / 3600} ${seconds / 3600 == 1 ? "hour" : "hours"}" : "${seconds / 60} ${seconds / 60 == 1 ? "minute" : "minutes"}"
  }

  fast_burn_threshold = var.fast_burn_rate * var.error_budget
  slow_burn_threshold = var.slow_burn_rate * var.error_budget

  request_dimensions = {
    Service   = local.service
    Stack     = var.stack_name
    Synthetic = "false"
  }
  error_dimensions = merge(local.request_dimensions, { Outcome = "server_error" })

  # The same dimensions as the dashboard's flat metric lists.
  total_metric  = [local.namespace, "Requests", "Service", local.service, "Stack", var.stack_name, "Synthetic", "false"]
  errors_metric = concat(local.total_metric, ["Outcome", "server_error"])
}

# --- Paging topic ---------------------------------------------------------------

resource "aws_sns_topic" "paging" {
  name              = var.topic_name
  display_name      = var.topic_display_name
  kms_master_key_id = local.kms_key_id
}

resource "aws_sns_topic_subscription" "email" {
  count = nonsensitive(var.alarm_email != "") ? 1 : 0

  topic_arn = aws_sns_topic.paging.arn
  protocol  = "email"
  endpoint  = var.alarm_email
}

# --- API alarms -----------------------------------------------------------------

resource "aws_cloudwatch_metric_alarm" "http_5xx" {
  alarm_name          = var.http_5xx_alarm_name
  alarm_description   = "HTTP API 5xx error rate is elevated."
  namespace           = "AWS/ApiGateway"
  metric_name         = "5xx"
  dimensions          = { ApiId = var.api_id }
  statistic           = "Average"
  period              = 60
  evaluation_periods  = 5
  threshold           = var.http_5xx_threshold
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.paging.arn]
  ok_actions          = [aws_sns_topic.paging.arn]
}

resource "aws_cloudwatch_metric_alarm" "http_latency_p95" {
  alarm_name          = var.http_latency_p95_alarm_name
  alarm_description   = "HTTP API p95 latency is elevated."
  namespace           = "AWS/ApiGateway"
  metric_name         = "Latency"
  dimensions          = { ApiId = var.api_id }
  extended_statistic  = "p95"
  period              = 60
  evaluation_periods  = 5
  threshold           = var.latency_p95_threshold_ms
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.paging.arn]
  ok_actions          = [aws_sns_topic.paging.arn]
}

# --- Burn-rate alarms -----------------------------------------------------------
# Each window alarm computes the error ratio over one window. They have no actions;
# the composite alarms below combine a long and a short window and notify.

resource "aws_cloudwatch_metric_alarm" "fast_burn_long" {
  alarm_name          = var.fast_burn_long_alarm_name
  alarm_description   = "Availability error budget burning at ${var.fast_burn_rate}x over ${local.window_text.fast_long}."
  threshold           = local.fast_burn_threshold
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  datapoints_to_alarm = 1
  treat_missing_data  = "notBreaching"

  metric_query {
    id          = "ratio"
    label       = "error ratio"
    expression  = "IF(total > 0, FILL(errors, 0) / total, 0)"
    return_data = true
  }

  metric_query {
    id          = "errors"
    return_data = false
    metric {
      namespace   = local.namespace
      metric_name = "Requests"
      dimensions  = local.error_dimensions
      period      = local.window_seconds.fast_long
      stat        = "Sum"
    }
  }

  metric_query {
    id          = "total"
    return_data = false
    metric {
      namespace   = local.namespace
      metric_name = "Requests"
      dimensions  = local.request_dimensions
      period      = local.window_seconds.fast_long
      stat        = "Sum"
    }
  }
}

resource "aws_cloudwatch_metric_alarm" "fast_burn_short" {
  alarm_name          = var.fast_burn_short_alarm_name
  alarm_description   = "Availability error budget burning at ${var.fast_burn_rate}x over ${local.window_text.fast_short}."
  threshold           = local.fast_burn_threshold
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  datapoints_to_alarm = 1
  treat_missing_data  = "notBreaching"

  metric_query {
    id          = "ratio"
    label       = "error ratio"
    expression  = "IF(total > 0, FILL(errors, 0) / total, 0)"
    return_data = true
  }

  metric_query {
    id          = "errors"
    return_data = false
    metric {
      namespace   = local.namespace
      metric_name = "Requests"
      dimensions  = local.error_dimensions
      period      = local.window_seconds.fast_short
      stat        = "Sum"
    }
  }

  metric_query {
    id          = "total"
    return_data = false
    metric {
      namespace   = local.namespace
      metric_name = "Requests"
      dimensions  = local.request_dimensions
      period      = local.window_seconds.fast_short
      stat        = "Sum"
    }
  }
}

resource "aws_cloudwatch_metric_alarm" "slow_burn_long" {
  alarm_name          = var.slow_burn_long_alarm_name
  alarm_description   = "Availability error budget burning at ${var.slow_burn_rate}x over ${local.window_text.slow_long}."
  threshold           = local.slow_burn_threshold
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  datapoints_to_alarm = 1
  treat_missing_data  = "notBreaching"

  metric_query {
    id          = "ratio"
    label       = "error ratio"
    expression  = "IF(total > 0, FILL(errors, 0) / total, 0)"
    return_data = true
  }

  metric_query {
    id          = "errors"
    return_data = false
    metric {
      namespace   = local.namespace
      metric_name = "Requests"
      dimensions  = local.error_dimensions
      period      = local.window_seconds.slow_long
      stat        = "Sum"
    }
  }

  metric_query {
    id          = "total"
    return_data = false
    metric {
      namespace   = local.namespace
      metric_name = "Requests"
      dimensions  = local.request_dimensions
      period      = local.window_seconds.slow_long
      stat        = "Sum"
    }
  }
}

resource "aws_cloudwatch_metric_alarm" "slow_burn_short" {
  alarm_name          = var.slow_burn_short_alarm_name
  alarm_description   = "Availability error budget burning at ${var.slow_burn_rate}x over ${local.window_text.slow_short}."
  threshold           = local.slow_burn_threshold
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  datapoints_to_alarm = 1
  treat_missing_data  = "notBreaching"

  metric_query {
    id          = "ratio"
    label       = "error ratio"
    expression  = "IF(total > 0, FILL(errors, 0) / total, 0)"
    return_data = true
  }

  metric_query {
    id          = "errors"
    return_data = false
    metric {
      namespace   = local.namespace
      metric_name = "Requests"
      dimensions  = local.error_dimensions
      period      = local.window_seconds.slow_short
      stat        = "Sum"
    }
  }

  metric_query {
    id          = "total"
    return_data = false
    metric {
      namespace   = local.namespace
      metric_name = "Requests"
      dimensions  = local.request_dimensions
      period      = local.window_seconds.slow_short
      stat        = "Sum"
    }
  }
}

resource "aws_cloudwatch_composite_alarm" "fast_burn_page" {
  alarm_name        = var.fast_burn_page_alarm_name
  alarm_description = "PAGE - availability error budget burning at ${var.fast_burn_rate}x (${local.window_label.fast_long} and ${local.window_label.fast_short})."
  alarm_rule        = "ALARM(\"${aws_cloudwatch_metric_alarm.fast_burn_long.alarm_name}\") AND ALARM(\"${aws_cloudwatch_metric_alarm.fast_burn_short.alarm_name}\")"
  alarm_actions     = [aws_sns_topic.paging.arn]
  ok_actions        = [aws_sns_topic.paging.arn]
}

resource "aws_cloudwatch_composite_alarm" "slow_burn_ticket" {
  alarm_name        = var.slow_burn_ticket_alarm_name
  alarm_description = "TICKET - availability error budget burning at ${var.slow_burn_rate}x (${local.window_label.slow_long} and ${local.window_label.slow_short})."
  alarm_rule        = "ALARM(\"${aws_cloudwatch_metric_alarm.slow_burn_long.alarm_name}\") AND ALARM(\"${aws_cloudwatch_metric_alarm.slow_burn_short.alarm_name}\")"
  alarm_actions     = [aws_sns_topic.paging.arn]
  ok_actions        = [aws_sns_topic.paging.arn]
}

# --- SLO dashboard --------------------------------------------------------------

resource "aws_cloudwatch_dashboard" "slo" {
  dashboard_name = local.dashboard_name

  dashboard_body = jsonencode({
    start = "-P28D"
    widgets = [
      {
        type   = "metric"
        x      = 0
        y      = 0
        width  = 6
        height = 6
        properties = {
          title                = "Availability SLI (28d)"
          view                 = "singleValue"
          stat                 = "Sum"
          period               = 2419200
          setPeriodToTimeRange = true
          region               = var.region
          metrics = [
            [{ expression = "1 - FILL(m1, 0) / m2", label = "SLI", id = "e1" }],
            concat(local.errors_metric, [{ id = "m1", visible = false }]),
            concat(local.total_metric, [{ id = "m2", visible = false }]),
          ]
        }
      },
      {
        type   = "metric"
        x      = 6
        y      = 0
        width  = 6
        height = 6
        properties = {
          title                = "Error budget remaining (28d)"
          view                 = "singleValue"
          stat                 = "Sum"
          period               = 2419200
          setPeriodToTimeRange = true
          region               = var.region
          metrics = [
            [{ expression = "100 * (1 - (FILL(m1, 0) / m2) / ${var.error_budget})", label = "Budget remaining %", id = "e1" }],
            concat(local.errors_metric, [{ id = "m1", visible = false }]),
            concat(local.total_metric, [{ id = "m2", visible = false }]),
          ]
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 0
        width  = 12
        height = 6
        properties = {
          title  = "Burn rate"
          view   = "timeSeries"
          stat   = "Sum"
          period = 3600
          region = var.region
          metrics = [
            [{ expression = "(FILL(m1, 0) / m2) / ${var.error_budget}", label = "Burn rate (${local.window_label.fast_long})", id = "e1" }],
            concat(local.errors_metric, [{ id = "m1", visible = false, period = local.window_seconds.fast_long }]),
            concat(local.total_metric, [{ id = "m2", visible = false, period = local.window_seconds.fast_long }]),
            [{ expression = "(FILL(m3, 0) / m4) / ${var.error_budget}", label = "Burn rate (${local.window_label.slow_long})", id = "e2" }],
            concat(local.errors_metric, [{ id = "m3", visible = false, period = local.window_seconds.slow_long }]),
            concat(local.total_metric, [{ id = "m4", visible = false, period = local.window_seconds.slow_long }]),
          ]
          annotations = {
            horizontal = [
              { label = "Page (${var.fast_burn_rate}x)", value = var.fast_burn_rate },
              { label = "Ticket (${var.slow_burn_rate}x)", value = var.slow_burn_rate },
            ]
          }
        }
      },
      {
        type   = "metric"
        x      = 0
        y      = 6
        width  = 24
        height = 6
        properties = {
          title  = "Latency p95"
          view   = "timeSeries"
          period = 60
          region = var.region
          metrics = [
            ["AWS/ApiGateway", "Latency", "ApiId", var.api_id, { stat = "p95", label = "p95 (ms)" }],
          ]
          annotations = {
            horizontal = [
              { label = "Objective (${var.latency_p95_threshold_ms} ms)", value = var.latency_p95_threshold_ms },
            ]
          }
        }
      },
    ]
  })
}

# --- Canary artifacts bucket ----------------------------------------------------

resource "aws_s3_bucket" "artifacts" {
  #checkov:skip=CKV_AWS_18:The adopted canary bucket has no access logging, and adding it would change the bucket at the Card 7 import
  #checkov:skip=CKV_AWS_21:The adopted canary bucket is unversioned and its artifacts expire after 30 days, so enabling versioning would change the bucket at the Card 7 import
  #checkov:skip=CKV_AWS_144:Canary artifacts are disposable and expire after 30 days, so no cross-region replica is needed
  #checkov:skip=CKV2_AWS_62:Nothing consumes events from the canary artifacts bucket
  bucket = var.bucket_name
}

resource "aws_s3_bucket_server_side_encryption_configuration" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = var.kms_key_arn
    }
  }
}

resource "aws_s3_bucket_public_access_block" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "artifacts" {
  #checkov:skip=CKV_AWS_300:The live rule has no abort-incomplete-multipart-upload action, and adding one would change the adopted bucket; the canary uploads small objects
  bucket = aws_s3_bucket.artifacts.id

  rule {
    id     = "expire-canary-artifacts"
    status = "Enabled"

    filter {}

    expiration {
      days = var.artifact_expiration_days
    }
  }
}

# --- Canary role ----------------------------------------------------------------

resource "aws_iam_role" "canary" {
  name = var.canary_role_name

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Principal = { Service = "lambda.amazonaws.com" }
        Action    = "sts:AssumeRole"
      },
    ]
  })
}

# The bucket ARN is built from the bucket name, so the policy is known at plan.
resource "aws_iam_role_policy" "canary" {
  name = "canary-permissions"
  role = aws_iam_role.canary.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:PutObject", "s3:GetObject", "s3:GetBucketLocation"]
        Resource = [local.bucket_arn, "${local.bucket_arn}/*"]
      },
      {
        Effect   = "Allow"
        Action   = ["s3:ListAllMyBuckets"]
        Resource = "*"
      },
      # PutMetricData supports no resource types, so Resource stays "*" and the
      # namespace condition is its only limit.
      {
        Effect    = "Allow"
        Action    = ["cloudwatch:PutMetricData"]
        Resource  = "*"
        Condition = { StringEquals = { "cloudwatch:namespace" = "CloudWatchSynthetics" } }
      },
      {
        Effect   = "Allow"
        Action   = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = local.log_group_arn
      },
      {
        Effect   = "Allow"
        Action   = ["kms:GenerateDataKey", "kms:Decrypt"]
        Resource = var.kms_key_arn
      },
    ]
  })
}

# --- Health canary --------------------------------------------------------------

# The one data source in the repo's modules (design D6): Terraform has no zip
# function, and aws_synthetics_canary takes code only as a zip file or an S3 object.
# The hash in the file name changes the path when the script changes, because the
# provider compares zip_file as a path.
data "archive_file" "canary" {
  type        = "zip"
  output_path = "${path.module}/.canary-${substr(filesha256("${path.module}/canary/index.js"), 0, 12)}.zip"

  source {
    content  = file("${path.module}/canary/index.js")
    filename = "nodejs/node_modules/index.js"
  }
}

resource "aws_synthetics_canary" "health" {
  name                 = var.canary_name
  artifact_s3_location = "s3://${var.bucket_name}/canary"
  execution_role_arn   = aws_iam_role.canary.arn
  runtime_version      = var.runtime_version
  handler              = "index.handler"
  zip_file             = data.archive_file.canary.output_path
  start_canary         = true

  schedule {
    expression = var.schedule_expression
  }

  run_config {
    timeout_in_seconds    = 60
    environment_variables = { GREETER_BASE_URL = var.api_endpoint }
  }

  depends_on = [aws_iam_role_policy.canary]
}

resource "aws_cloudwatch_metric_alarm" "canary_success" {
  alarm_name          = var.canary_success_alarm_name
  alarm_description   = "greeter-http health canary is failing its checks."
  namespace           = "CloudWatchSynthetics"
  metric_name         = "SuccessPercent"
  dimensions          = { CanaryName = aws_synthetics_canary.health.name }
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 1
  threshold           = 100
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "breaching"
  alarm_actions       = [aws_sns_topic.paging.arn]
  ok_actions          = [aws_sns_topic.paging.arn]
}
