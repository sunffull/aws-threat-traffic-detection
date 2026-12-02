locals {
  dashboard_period = 300
}

resource "aws_cloudwatch_dashboard" "security" {
  dashboard_name = "${var.project_name}-security-monitoring"

  dashboard_body = jsonencode({
    widgets = concat(
      [
        {
          type   = "metric"
          x      = 0
          y      = 0
          width  = 12
          height = 6
          properties = {
            title  = "서비스별 차단·탐지 건수"
            region = var.aws_region
            view   = "timeSeries"
            stat   = "Sum"
            period = local.dashboard_period
            metrics = [
              for key, label in local.blocked_metrics : [
                local.metric_namespace,
                aws_cloudwatch_log_metric_filter.security[key].metric_transformation[0].name,
                { label = label }
              ]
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
            title  = "WAF 차단율 (허용·차단 요청 기준)"
            region = var.aws_region
            view   = "timeSeries"
            stat   = "Sum"
            period = local.dashboard_period
            metrics = [
              [local.metric_namespace, aws_cloudwatch_log_metric_filter.security["waf_blocked"].metric_transformation[0].name, { id = "blocked", visible = false }],
              [local.metric_namespace, aws_cloudwatch_log_metric_filter.security["waf_allowed"].metric_transformation[0].name, { id = "allowed", visible = false }],
              # 요청이 없는 구간은 차단율을 계산하지 않음
              [{ expression = "IF(allowed + blocked > 0, 100 * blocked / (allowed + blocked))", id = "block_rate", label = "차단율 (%)" }]
            ]
            yAxis = { left = { min = 0, max = 100 } }
          }
        }
      ],
      length(local.scenario_metrics) == 0 ? [] : [
        {
          type   = "metric"
          x      = 0
          y      = 6
          width  = 24
          height = 6
          properties = {
            title  = "시나리오별 차단 추이"
            region = var.aws_region
            view   = "timeSeries"
            stat   = "Sum"
            period = local.dashboard_period
            metrics = [
              for key in keys(local.scenario_metrics) : [
                local.metric_namespace,
                aws_cloudwatch_log_metric_filter.security[key].metric_transformation[0].name,
                { label = key }
              ]
            ]
          }
        }
      ]
    )
  })
}
