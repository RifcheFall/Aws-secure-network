resource "aws_sns_topic" "alerts" {
  name = "${var.name}-security-alerts"
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# Allow EventBridge to post into the topic.
resource "aws_sns_topic_policy" "alerts" {
  arn = aws_sns_topic.alerts.arn
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "events.amazonaws.com" }
      Action    = "sns:Publish"
      Resource  = aws_sns_topic.alerts.arn
    }]
  })
}

locals {
  alert_rules = {
    root-login = {
      source        = ["aws.signin"]
      "detail-type" = ["AWS Console Sign In via CloudTrail"]
      detail        = { userIdentity = { type = ["Root"] } }
    }
    sg-open-to-world = {
      source        = ["aws.ec2"]
      "detail-type" = ["AWS API Call via CloudTrail"]
      detail = {
        eventName = ["AuthorizeSecurityGroupIngress"]
        requestParameters = {
          ipPermissions = { items = { ipRanges = { items = { cidrIp = ["0.0.0.0/0"] } } } }
        }
      }
    }
    guardduty-finding = {
      source        = ["aws.guardduty"]
      "detail-type" = ["GuardDuty Finding"]
      detail        = { severity = [{ numeric = [">=", 4] }] }
    }
  }
}

resource "aws_cloudwatch_event_rule" "alert" {
  for_each      = local.alert_rules
  name          = "${var.name}-${each.key}"
  event_pattern = jsonencode(each.value)
}

resource "aws_cloudwatch_event_target" "sns" {
  for_each = aws_cloudwatch_event_rule.alert
  rule     = each.value.name
  arn      = aws_sns_topic.alerts.arn
}

