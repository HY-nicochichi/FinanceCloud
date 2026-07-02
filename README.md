## FinanceCloud
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow)](https://opensource.org/licenses/MIT)
[![Docker](https://img.shields.io/badge/Docker-blue?style=flat&logo=docker&logoColor=white)](https://www.docker.com/)
[![AWS](https://custom-icon-badges.demolab.com/badge/AWS-orange?style=flat&logo=aws&logoColor=white)](https://aws.amazon.com/)
[![Tarraform](https://img.shields.io/badge/Terraform-indigo?style=flat&logo=terraform&logoColor=white)](https://www.hashicorp.com/en/products/terraform)

AWS (MiniStack) + Terraform finance application
 - Lambda (Python3.12)
 - API Gateway
 - DynamoDB
 - SQS
 - S3

### How to run
```bash
docker compose up -d
```

### How to use
STEP1: Set API_BASE_URL
```bash
export API_BASE_URL="api_base_url in terraform container log"
```  
STEP2: Register an expense
```bash
curl -X POST "$API_BASE_URL/expense" \
  -H "Content-Type: application/json" \
  -d '{
    "description": "cafe",
    "amount": 1500
  }'
```
STEP3: Create a CSV
```bash
curl -X POST "$API_BASE_URL/csv/request" \
  -H "Content-Type: application/json" \
  -d '{
    "month": "YYYY-MM"
  }'
```
STEP4: Get the CSV URL
```bash
curl -X GET "$API_BASE_URL/csv/url?month=YYYY-MM"
```
STEP5: Access the CSV URL
