terraform {
  required_version = ">= 1.6.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.region
}

data "aws_caller_identity" "current" {}

locals {
  prefix = "${var.project}-${data.aws_caller_identity.current.account_id}-${var.region}"
}

resource "aws_s3_bucket" "input" {
  bucket = "${local.prefix}-input"
}
resource "aws_s3_bucket" "output" {
  bucket = "${local.prefix}-output"
}
resource "aws_s3_bucket_versioning" "input" {
  bucket = aws_s3_bucket.input.id
  versioning_configuration {
    status = "Enabled"
  }
}
resource "aws_s3_bucket_versioning" "output" {
  bucket = aws_s3_bucket.output.id
  versioning_configuration {
    status = "Enabled"
  }
}
resource "aws_s3_bucket_public_access_block" "private" {
  for_each = { input = aws_s3_bucket.input.id, output = aws_s3_bucket.output.id }
  bucket = each.value
  block_public_acls = true
  block_public_policy = true
  ignore_public_acls = true
  restrict_public_buckets = true
}
resource "aws_s3_bucket_server_side_encryption_configuration" "encrypted" {
  for_each = { input = aws_s3_bucket.input.id, output = aws_s3_bucket.output.id }
  bucket = each.value
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}
resource "aws_dynamodb_table" "metadata" {
  name = "${var.project}-metadata"
  billing_mode = "PAY_PER_REQUEST"
  hash_key = "event_id"
  attribute {
    name = "event_id"
    type = "S"
  }
  server_side_encryption {
    enabled = true
  }
}
resource "aws_cloudwatch_log_group" "processor" {
  name = "/aws/lambda/${var.project}-processor"
  retention_in_days = 14
}
resource "aws_iam_role" "processor" {
  name = "${var.project}-lambda-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "lambda.amazonaws.com" }, Action = "sts:AssumeRole" }]
  })
}
resource "aws_iam_role_policy" "processor" {
  role = aws_iam_role.processor.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = ["s3:GetObject", "s3:GetObjectVersion"], Resource = "${aws_s3_bucket.input.arn}/uploads/*" },
      { Effect = "Allow", Action = ["s3:PutObject"], Resource = "${aws_s3_bucket.output.arn}/thumbnails/*" },
      { Effect = "Allow", Action = ["dynamodb:GetItem", "dynamodb:PutItem"], Resource = aws_dynamodb_table.metadata.arn },
      { Effect = "Allow", Action = ["logs:CreateLogStream", "logs:PutLogEvents"], Resource = "${aws_cloudwatch_log_group.processor.arn}:*" }
    ]
  })
}
resource "aws_lambda_function" "processor" {
  function_name = "${var.project}-processor"
  role = aws_iam_role.processor.arn
  filename = "${path.module}/../build/function.zip"
  source_code_hash = filebase64sha256("${path.module}/../build/function.zip")
  handler = "handler.lambda_handler"
  runtime = "python3.12"
  architectures = ["x86_64"]
  timeout = 30
  memory_size = 512
  reserved_concurrent_executions = 5
  environment {
    variables = {
      OUTPUT_BUCKET = aws_s3_bucket.output.id
      METADATA_TABLE = aws_dynamodb_table.metadata.name
    }
  }
  depends_on = [aws_iam_role_policy.processor, aws_cloudwatch_log_group.processor]
}
resource "aws_lambda_permission" "allow_s3" {
  statement_id = "AllowS3Invoke"
  action = "lambda:InvokeFunction"
  function_name = aws_lambda_function.processor.function_name
  principal = "s3.amazonaws.com"
  source_arn = aws_s3_bucket.input.arn
  source_account = data.aws_caller_identity.current.account_id
}
resource "aws_s3_bucket_notification" "input" {
  bucket = aws_s3_bucket.input.id
  lambda_function {
    lambda_function_arn = aws_lambda_function.processor.arn
    events = ["s3:ObjectCreated:*"]
    filter_prefix = "uploads/"
  }
  depends_on = [aws_lambda_permission.allow_s3, aws_s3_bucket_versioning.input]
}
resource "aws_sns_topic" "alerts" {
  name = "${var.project}-alerts"
}
resource "aws_sns_topic_subscription" "email" {
  count = var.alert_email == "" ? 0 : 1
  topic_arn = aws_sns_topic.alerts.arn
  protocol = "email"
  endpoint = var.alert_email
}
resource "aws_cloudwatch_metric_alarm" "errors" {
  alarm_name = "${var.project}-lambda-errors"
  namespace = "AWS/Lambda"
  metric_name = "Errors"
  dimensions = { FunctionName = aws_lambda_function.processor.function_name }
  statistic = "Sum"
  period = 60
  evaluation_periods = 1
  threshold = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data = "notBreaching"
  alarm_actions = [aws_sns_topic.alerts.arn]
}
