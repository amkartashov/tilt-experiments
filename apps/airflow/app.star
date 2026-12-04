lib = load_dynamic('../../lib/lib.star')['globals']
s3_bucket = load_dynamic('../s3/app.star')['bucket']

def app(cfg):
    """Apache Airflow (official chart, with its PostgreSQL) and its web UI and API; see README.md. Depends on
    S3, creates its buckets cfg.airflow.logs_bucket and cfg.airflow.dags_bucket."""
    url = lib.url(cfg, 'airflow')
    resource_deps = ['s3'] + s3_bucket(cfg, cfg.airflow.logs_bucket) + s3_bucket(cfg, cfg.airflow.dags_bucket)
    lib.helm(cfg, 'airflow', {
        'createUserJob': {'defaultUser': {'username': cfg.airflow.user, 'password': cfg.airflow.password}},
        'config': {'api': {'base_url': url}},
        'ingress': {'apiServer': {'enabled': True, 'hosts': [{'name': lib.hostname('airflow')}]}},
    }, chart='airflow', repo='https://airflow.apache.org', version='1.22.0',
             values_files=['apps/airflow/values.yaml'], resource_deps=resource_deps, links=[url])
    return resource_deps
