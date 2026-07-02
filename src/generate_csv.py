from typing import TYPE_CHECKING
from io import StringIO
from csv import writer
from json import loads, dumps
from os import getenv
from boto3 import client
if TYPE_CHECKING:
    from types_boto3_s3 import S3Client
    from types_boto3_dynamodb import DynamoDBClient

s3: 'S3Client' = client('s3', endpoint_url=getenv('S3_URL'))
dynamodb: 'DynamoDBClient' = client('dynamodb', endpoint_url=getenv('DYNAMODB_URL'))

def handler(event: dict, _) -> dict:
    for record in event.get('Records'):
        body: dict = loads(record['body'])
        month: str = body.get('month')
        response = dynamodb.scan(
            TableName='ExpenseTable',
            FilterExpression='begins_with(#dt, :month)',
            ExpressionAttributeNames={'#dt': 'date'},
            ExpressionAttributeValues={':month': {'S': month}}
        )
        csv_buffer = StringIO()
        csv_writer = writer(csv_buffer)
        csv_writer.writerow(['日付', '内容', '金額'])
        total = 0
        for item in response.get('Items'):
            date = item.get('date').get('S')
            description = item.get('description').get('S')
            amount = int(item.get('amount').get('N'))
            csv_writer.writerow([date, description, amount])
            total += amount
        csv_writer.writerow(['合計支出', '', f'{total}円'])
        s3.put_object(
            Bucket='finance-cloud-reports',
            Key=f'reports/{month}.csv',
            Body=csv_buffer.getvalue().encode('utf-8-sig'),
            ContentType='text/csv'
        )
