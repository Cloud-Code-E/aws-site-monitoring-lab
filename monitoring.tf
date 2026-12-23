variable "alert_email" {
  description = "Email address for monitoring alerts"
  type        = string
  sensitive   = true
}

resource "aws_sns_topic" "alerts" {
  name = "aws-site-monitoring-alerts"
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

resource "aws_lb_target_group" "heartbeat" {
  name        = "aws-site-heartbeat-tg"
  port        = 8080
  protocol    = "HTTP"
  vpc_id      = aws_vpc.lab.id
  target_type = "instance"

  health_check {
    path                = "/health"
    matcher             = "200"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }
}

resource "aws_lb_target_group_attachment" "heartbeat" {
  target_group_arn = aws_lb_target_group.heartbeat.arn
  target_id        = aws_instance.app.id
  port             = 8080
}

resource "aws_lb_listener_rule" "heartbeat" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 10

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.heartbeat.arn
  }

  condition {
    path_pattern {
      values = ["/heartbeat"]
    }
  }

  condition {
    http_request_method {
      values = ["POST"]
    }
  }
}

resource "aws_cloudwatch_metric_alarm" "heartbeat_missing" {
  alarm_name          = "home-lab-heartbeat-missing"
  alarm_description   = "No successful site heartbeats received"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "HTTPCode_Target_2XX_Count"
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 3
  datapoints_to_alarm = 3
  threshold           = 1
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "breaching"

  dimensions = {
    LoadBalancer = aws_lb.app.arn_suffix
    TargetGroup  = aws_lb_target_group.heartbeat.arn_suffix
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]

  depends_on = [aws_lb_listener_rule.heartbeat]
}
