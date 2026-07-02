from typing import TYPE_CHECKING
from datetime import datetime, UTC
from uuid import uuid4
from os import getenv
from json import dumps, loads
from boto3 import client
if TYPE_CHECKING:
    from types_boto3_dynamodb import DynamoDBClient

dynamodb: 'DynamoDBClient' = client('dynamodb', endpoint_url=getenv('DYNAMODB_URL'))

def handler(event: dict, _) -> dict:
    try:
        expense_id = str(uuid4())
        body: dict = loads(event.get('body'))
        dynamodb.put_item(
            TableName='ExpenseTable',
            Item={
                'date': {'S': datetime.now(UTC).strftime('%Y-%m-%d')},
                'expense_id': {'S': expense_id},
                'description': {'S': body.get('description')},
                'amount': {'N': str(body.get('amount'))}
            }
        )
        return {
            'statusCode': 201,
            'body': dumps({'msg': f'Created expense {expense_id}'})
        }
    except Exception:
        return {
            'statusCode': 500,
            'body': dumps({'msg': 'Failed to register expense'})
        }
