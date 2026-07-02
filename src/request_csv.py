from typing import TYPE_CHECKING
from os import getenv
from json import dumps, loads
from boto3 import client
if TYPE_CHECKING:
    from types_boto3_sqs import SQSClient

sqs: 'SQSClient' = client('sqs', endpoint_url=getenv('SQS_URL'))

def handler(event: dict, _) -> dict:
    try:
        body: dict = loads(event.get('body'))
        month: str = body.get('month')
        sqs.send_message(
            QueueUrl=getenv('QUEUE_URL'), MessageBody=dumps({'month': month})
        )
        return {
            'statusCode': 202,
            'body': dumps({'msg': f'Started {month} CSV generation'})
        }
    except Exception:
        return {
            'statusCode': 500,
            'body': dumps({'msg': 'Failed to start CSV generation'})
        }
