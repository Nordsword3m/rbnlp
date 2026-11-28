mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
    }
  }

  mock_data "aws_availability_zones" {
    defaults = {
      names = ["eu-west-2a", "eu-west-2b"]
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }

}

run "https_termination_and_redirect" {
  command = plan

  assert {
    condition     = aws_acm_certificate.main.domain_name == "redenbot.com" && aws_acm_certificate.main.validation_method == "DNS"
    error_message = "The ACM certificate must use DNS validation for redenbot.com."
  }

  assert {
    condition     = aws_lb_listener.https.port == 443 && aws_lb_listener.https.protocol == "HTTPS" && aws_lb_listener.https.default_action[0].type == "forward"
    error_message = "HTTPS must terminate at the ALB and forward to the application target group."
  }

  assert {
    condition     = aws_lb_listener.http.port == 80 && aws_lb_listener.http.default_action[0].type == "redirect" && aws_lb_listener.http.default_action[0].redirect[0].protocol == "HTTPS" && aws_lb_listener.http.default_action[0].redirect[0].host == "redenbot.com" && aws_lb_listener.http.default_action[0].redirect[0].status_code == "HTTP_301"
    error_message = "HTTP must redirect permanently to HTTPS on redenbot.com."
  }

  assert {
    condition     = aws_route53_record.application.name == "redenbot.com" && aws_route53_record.application.type == "A" && length(aws_route53_record.application.alias) == 1
    error_message = "The application hostname must use an A alias."
  }

  assert {
    condition     = anytrue([for rule in aws_security_group.alb.ingress : rule.from_port == 443 && rule.to_port == 443 && contains(rule.cidr_blocks, "0.0.0.0/0")]) && aws_lb_target_group.main.port == 80 && aws_lb_target_group.main.health_check[0].path == "/health"
    error_message = "The ALB must allow HTTPS while retaining HTTP port 80 target health checks."
  }
}
