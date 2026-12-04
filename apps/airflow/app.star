lib = load_dynamic('../../lib/lib.star')['globals']
s3 = load_dynamic('../s3/app.star')

def app(cfg):
    """Apache Airflow (official chart, with its PostgreSQL) and its web UI and API; see README.md. Depends on
    S3, Snowflake and MySQL, creates its S3 buckets cfg.airflow.logs_bucket (task logs) and cfg.airflow.dags_bucket
    (DAGs, the only DAG bundle, filled from apps/airflow/dags with the button "Sync DAGs"); connections aws_default,
    snowflake_default and mysql_default, in Airflow's database (resource airflow-connections), so they show in the
    UI."""
    url = lib.url(cfg, 'airflow')
    # imported into Airflow's database (overwriting changes made in the UI) when Tilt starts and when they change;
    # aws_default also in the environment (takes precedence): task pods upload their logs after the task, when they
    # only see the environment
    connections = {
        # S3 of the app s3 at its public URL (task logs, DAG bundle, DAGs); its keys come from the environment
        # (values.yaml)
        'aws_default': {
            'conn_type': 'aws',
            'extra': str(encode_json({'endpoint_url': lib.url(cfg, 's3'), 'region_name': 'us-east-1'})),
        },
        # the app snowflake (fakesnow, any account, user and password) through Traefik: the hook always uses HTTPS,
        # *.localhost.direct resolves to Traefik in the cluster too (apps/traefik/app.star)
        'snowflake_default': {
            'conn_type': 'snowflake',
            'login': 'airflow',
            'password': 'airflow',
            'extra': str(encode_json({'account': 'fakesnow', 'host': lib.hostname('snowflake'), 'port': 443})),
        },
        # the app mysql, database cfg.mysql.database (source of the DAG mysql_to_snowflake); not HTTP, so at its Service
        'mysql_default': {
            'conn_type': 'mysql',
            'host': 'mysql',
            'port': 3306,
            'login': 'root',
            'password': cfg.mysql.root_password,
            'schema': cfg.mysql.database,
        },
    }
    resource_deps = (['s3', 'snowflake', 'mysql'] +
                     s3['bucket'](cfg, cfg.airflow.logs_bucket) + s3['bucket'](cfg, cfg.airflow.dags_bucket))
    lib.helm(cfg, 'airflow', {
        'createUserJob': {'defaultUser': {'username': cfg.airflow.user, 'password': cfg.airflow.password}},
        'config': {
            'api': {'base_url': url},
            'logging': {
                'remote_logging': 'True',
                'remote_base_log_folder': 's3://%s' % cfg.airflow.logs_bucket,
                'remote_log_conn_id': 'aws_default',
            },
            # one line: the chart renders it into airflow.cfg
            'dag_processor': {'dag_bundle_config_list': ' '.join(str(encode_json([{
                'name': 'dags',
                'classpath': 'airflow.providers.amazon.aws.bundles.s3.S3DagBundle',
                'kwargs': {'aws_conn_id': 'aws_default', 'bucket_name': cfg.airflow.dags_bucket,
                           'refresh_interval': 30},
            }])).split())},
        },
        'ingress': {'apiServer': {'enabled': True, 'hosts': [{'name': lib.hostname('airflow')}]}},
        'env': [{'name': 'AIRFLOW_CONN_AWS_DEFAULT', 'value': str(encode_json(connections['aws_default']))}],
    }, chart='airflow', repo='https://airflow.apache.org', version='1.22.0',
             values_files=['apps/airflow/values.yaml'], resource_deps=resource_deps, links=[url])
    s3['sync_button'](cfg, 'airflow', 'apps/airflow/dags', cfg.airflow.dags_bucket, 'Sync DAGs',
                      exclude=['__pycache__', '*.pyc'])

    # $0: kube context, $1: namespace, $2: connections (JSON)
    local_resource('airflow-connections', cmd=['sh', '-c', '''
        kubectl --context "$0" -n "$1" exec deploy/airflow-scheduler -c scheduler -- sh -c '
            printf "%s" "$1" > /tmp/connections.json && airflow connections import --overwrite /tmp/connections.json
        ' import "$2"
    ''', k8s_context(), cfg.namespace, str(encode_json(connections))], resource_deps=['airflow'], labels=['apps'])
    return resource_deps
