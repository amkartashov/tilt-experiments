from datetime import datetime
from airflow.sdk import DAG
from airflow.providers.standard.operators.python import PythonOperator

import platform

def print_hello():
    return f'Hello world from first Airflow DAG! Python {platform.python_version()}'

dag = DAG('hello_world', description='Hello World DAG',
          schedule='0 12 * * *',
          start_date=datetime(2017, 3, 20), catchup=False)

hello_operator = PythonOperator(task_id='hello_task', python_callable=print_hello, dag=dag)

hello_operator
