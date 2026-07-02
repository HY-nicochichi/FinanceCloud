variable "deployment_mode" {
  type    = string
  default = "local"
}

variable "aws_access_key" {
  type    = string
  default = ""
}

variable "aws_secret_key" {
  type    = string
  default = ""
}

locals {
  is_local_deployment = var.deployment_mode == "local"

  localhost_url    = local.is_local_deployment ? "http://localhost:4566" : null
  aws_endpoint_url = local.is_local_deployment ? "http://ministack:4566" : null
  aws_access_key   = local.is_local_deployment ? "mock_access_key" : var.aws_access_key
  aws_secret_key   = local.is_local_deployment ? "mock_secret_key" : var.aws_secret_key
}

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region                      = "ap-northeast-1"
  access_key                  = local.aws_access_key
  secret_key                  = local.aws_secret_key
  skip_credentials_validation = local.is_local_deployment
  skip_metadata_api_check     = local.is_local_deployment
  skip_requesting_account_id  = local.is_local_deployment
  s3_use_path_style           = local.is_local_deployment

  endpoints {
    iam        = local.aws_endpoint_url
    sqs        = local.aws_endpoint_url
    s3         = local.aws_endpoint_url
    dynamodb   = local.aws_endpoint_url
    lambda     = local.aws_endpoint_url
    apigateway = local.aws_endpoint_url
  }
}

resource "aws_iam_role" "lambda_role" {
  name = "finance-cloud-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole",
      Effect = "Allow",
      Principal = {Service = "lambda.amazonaws.com"}
    }]
  })
}

resource "aws_s3_bucket" "statement_bucket" {
  bucket = "finance-cloud-reports"
}

resource "aws_sqs_queue" "csv_request_queue" {
  name = "csv-request-queue"
}

resource "aws_dynamodb_table" "expense_table" {
  name         = "ExpenseTable"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "date"
  range_key    = "expense_id"

  attribute {
    type = "S"
    name = "date"
  }
  attribute {
    type = "S"
    name = "expense_id"
  }
}

data "archive_file" "add_expense_zip" {
  type        = "zip"
  source_file = "${path.module}/src/add_expense.py"
  output_path = "${path.module}/dist/add_expense.zip"
}

data "archive_file" "request_csv_zip" {
  type        = "zip"
  source_file = "${path.module}/src/request_csv.py"
  output_path = "${path.module}/dist/request_csv.zip"
}

data "archive_file" "generate_csv_zip" {
  type        = "zip"
  source_file = "${path.module}/src/generate_csv.py"
  output_path = "${path.module}/dist/generate_csv.zip"
}

data "archive_file" "get_csv_url_zip" {
  type        = "zip"
  source_file = "${path.module}/src/get_csv_url.py"
  output_path = "${path.module}/dist/get_csv_url.zip"
}

resource "aws_lambda_function" "add_expense" {
  filename         = data.archive_file.add_expense_zip.output_path
  function_name    = "add-expense-function"
  role             = aws_iam_role.lambda_role.arn
  handler          = "add_expense.handler"
  runtime          = "python3.12"
  source_code_hash = data.archive_file.add_expense_zip.output_base64sha256

  environment {
    variables = {
      DYNAMODB_URL = local.aws_endpoint_url
    }
  }
}

resource "aws_lambda_function" "request_csv" {
  filename         = data.archive_file.request_csv_zip.output_path
  function_name    = "request-csv-function"
  role             = aws_iam_role.lambda_role.arn
  handler          = "request_csv.handler"
  runtime          = "python3.12"
  source_code_hash = data.archive_file.request_csv_zip.output_base64sha256

  environment {
    variables = {
      QUEUE_URL = aws_sqs_queue.csv_request_queue.id
      SQS_URL   = local.aws_endpoint_url
    }
  }
}

resource "aws_lambda_function" "generate_csv" {
  filename         = data.archive_file.generate_csv_zip.output_path
  function_name    = "generate-csv-function"
  role             = aws_iam_role.lambda_role.arn
  handler          = "generate_csv.handler"
  runtime          = "python3.12"
  source_code_hash = data.archive_file.generate_csv_zip.output_base64sha256

  environment {
    variables = {
      S3_URL       = local.aws_endpoint_url
      DYNAMODB_URL = local.aws_endpoint_url
    }
  }
}

resource "aws_lambda_function" "get_csv_url" {
  filename         = data.archive_file.get_csv_url_zip.output_path
  function_name    = "get-csv-url-function"
  role             = aws_iam_role.lambda_role.arn
  handler          = "get_csv_url.handler"
  runtime          = "python3.12"
  source_code_hash = data.archive_file.get_csv_url_zip.output_base64sha256

  environment {
    variables = {
      S3_URL        = local.aws_endpoint_url
      LOCALHOST_URL = local.localhost_url
    }
  }
}

resource "aws_lambda_event_source_mapping" "csv_queue_trigger" {
  event_source_arn = aws_sqs_queue.csv_request_queue.arn
  function_name    = aws_lambda_function.generate_csv.arn
  batch_size       = 1
}

resource "aws_api_gateway_rest_api" "finance_api" {
  name = "FinanceCloudAPI"
}

resource "aws_api_gateway_resource" "expense_res" {
  rest_api_id = aws_api_gateway_rest_api.finance_api.id
  parent_id   = aws_api_gateway_rest_api.finance_api.root_resource_id
  path_part   = "expense"
}

resource "aws_api_gateway_method" "expense_post" {
  rest_api_id   = aws_api_gateway_rest_api.finance_api.id
  resource_id   = aws_api_gateway_resource.expense_res.id
  http_method   = "POST"
  authorization = "NONE"
}

resource "aws_api_gateway_integration" "expense_lambda" {
  rest_api_id             = aws_api_gateway_rest_api.finance_api.id
  resource_id             = aws_api_gateway_resource.expense_res.id
  http_method             = aws_api_gateway_method.expense_post.http_method
  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = aws_lambda_function.add_expense.invoke_arn
}

resource "aws_api_gateway_resource" "csv_res" {
  rest_api_id = aws_api_gateway_rest_api.finance_api.id
  parent_id   = aws_api_gateway_rest_api.finance_api.root_resource_id
  path_part   = "csv"
}

resource "aws_api_gateway_resource" "csv_request_res" {
  rest_api_id = aws_api_gateway_rest_api.finance_api.id
  parent_id   = aws_api_gateway_resource.csv_res.id
  path_part   = "request"
}

resource "aws_api_gateway_method" "csv_request_post" {
  rest_api_id   = aws_api_gateway_rest_api.finance_api.id
  resource_id   = aws_api_gateway_resource.csv_request_res.id
  http_method   = "POST"
  authorization = "NONE"
}

resource "aws_api_gateway_integration" "csv_request_lambda" {
  rest_api_id             = aws_api_gateway_rest_api.finance_api.id
  resource_id             = aws_api_gateway_resource.csv_request_res.id
  http_method             = aws_api_gateway_method.csv_request_post.http_method
  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = aws_lambda_function.request_csv.invoke_arn
}

resource "aws_api_gateway_resource" "csv_url_res" {
  rest_api_id = aws_api_gateway_rest_api.finance_api.id
  parent_id   = aws_api_gateway_resource.csv_res.id
  path_part   = "url"
}

resource "aws_api_gateway_method" "csv_url_get" {
  rest_api_id   = aws_api_gateway_rest_api.finance_api.id
  resource_id   = aws_api_gateway_resource.csv_url_res.id
  http_method   = "GET"
  authorization = "NONE"
}

resource "aws_api_gateway_integration" "csv_url_lambda" {
  rest_api_id             = aws_api_gateway_rest_api.finance_api.id
  resource_id             = aws_api_gateway_resource.csv_url_res.id
  http_method             = aws_api_gateway_method.csv_url_get.http_method
  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = aws_lambda_function.get_csv_url.invoke_arn
}

resource "aws_api_gateway_deployment" "finance_deploy" {
  depends_on = [
    aws_api_gateway_integration.expense_lambda,
    aws_api_gateway_integration.csv_request_lambda,
    aws_api_gateway_integration.csv_url_lambda
  ]
  rest_api_id = aws_api_gateway_rest_api.finance_api.id
}

resource "aws_api_gateway_stage" "local_stage" {
  deployment_id = aws_api_gateway_deployment.finance_deploy.id
  rest_api_id   = aws_api_gateway_rest_api.finance_api.id
  stage_name    = "local"
}

output "api_base_url" {
  value = local.is_local_deployment ? "${local.localhost_url}/restapis/${aws_api_gateway_rest_api.finance_api.id}/local/_user_request_" : "https://${aws_api_gateway_rest_api.finance_api.id}.execute-api.ap-northeast-1.amazonaws.com/local"
}
