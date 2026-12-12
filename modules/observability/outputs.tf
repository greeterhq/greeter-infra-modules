output "topic_arn" {
  description = "ARN of the paging topic."
  value       = aws_sns_topic.paging.arn
}

output "canary_name" {
  description = "Name of the health canary."
  value       = aws_synthetics_canary.health.name
}

output "dashboard_name" {
  description = "Name of the SLO dashboard."
  value       = aws_cloudwatch_dashboard.slo.dashboard_name
}

output "http_5xx_alarm_name" {
  description = "Name of the HTTP API 5xx alarm."
  value       = aws_cloudwatch_metric_alarm.http_5xx.alarm_name
}

output "http_latency_p95_alarm_name" {
  description = "Name of the HTTP API p95 latency alarm."
  value       = aws_cloudwatch_metric_alarm.http_latency_p95.alarm_name
}

output "fast_burn_long_alarm_name" {
  description = "Name of the long-window fast-burn alarm."
  value       = aws_cloudwatch_metric_alarm.fast_burn_long.alarm_name
}

output "fast_burn_short_alarm_name" {
  description = "Name of the short-window fast-burn alarm."
  value       = aws_cloudwatch_metric_alarm.fast_burn_short.alarm_name
}

output "slow_burn_long_alarm_name" {
  description = "Name of the long-window slow-burn alarm."
  value       = aws_cloudwatch_metric_alarm.slow_burn_long.alarm_name
}

output "slow_burn_short_alarm_name" {
  description = "Name of the short-window slow-burn alarm."
  value       = aws_cloudwatch_metric_alarm.slow_burn_short.alarm_name
}

output "fast_burn_page_alarm_name" {
  description = "Name of the composite alarm that pages on a fast burn."
  value       = aws_cloudwatch_composite_alarm.fast_burn_page.alarm_name
}

output "slow_burn_ticket_alarm_name" {
  description = "Name of the composite alarm that raises a ticket on a slow burn."
  value       = aws_cloudwatch_composite_alarm.slow_burn_ticket.alarm_name
}

output "canary_success_alarm_name" {
  description = "Name of the alarm on the canary's success percentage."
  value       = aws_cloudwatch_metric_alarm.canary_success.alarm_name
}
