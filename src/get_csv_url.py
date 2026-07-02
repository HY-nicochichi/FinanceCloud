from typing import TYPE_CHECKING
from os import getenv
from json import dumps
from boto3 import client
if TYPE_CHECKING:
    from types_boto3_s3 import S3Client

s3: 'S3Client' = client('s3', endpoint_url=getenv('S3_URL'))

def handler(event: dict, _) -> dict:
    try:
        query: dict = event.get('queryStringParameters')
        signed_url: str = s3.generate_presigned_url(
            ClientMethod='get_object',
            Params={
                'Bucket': 'finance-cloud-reports',
                'Key': f'reports/{query.get('month')}.csv'
            },
            ExpiresIn=1800
        )
        if getenv('LOCALHOST_URL'):
            signed_url = signed_url.replace(getenv('S3_URL'), getenv('LOCALHOST_URL'))
        return {
            'statusCode': 200,
            'body': dumps({'url': signed_url})
        }
    except Exception:
        return {
            'statusCode': 500,
            'body': dumps({'msg': 'Failed to generate URL'})
        }
