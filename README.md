# tilt-experiments

Local Kubernetes environment run by [Tilt](https://tilt.dev): a set of apps, each a Helm release, behind the Traefik
ingress controller at `*.localhost.direct`.

## Requirements

- Docker Desktop with Kubernetes enabled (context `docker-desktop`)
- `tilt` (0.35 or newer), `helm`
- `curl`, `unzip`, `openssl` (to download the `*.localhost.direct` certificate)

## Usage

```sh
tilt up --context docker-desktop                   # all apps
tilt up --context docker-desktop -- mysql s3       # only some apps (and the resources they depend on)
tilt args -- rabbitmq                              # change the selection of a running Tilt
tilt down --context docker-desktop                 # remove everything
```

`namespace` and `traefik` always run. Without a selection, all apps run except those with `<app>.enabled: false` in
the configuration; apps needed by the ones that run are deployed too. Apps that don't run aren't defined in Tilt.
Everything except Traefik is deployed to the namespace `tilt`.

## Configuration

[config.yaml](config.yaml) holds the settings (credentials, which UIs to deploy, TLS). To change them locally, create
`config.local.yaml` (gitignored) with only the keys to override; it is merged over `config.yaml`. A running Tilt
applies changes on save.

With `tls: true` (default), apps are served over HTTPS with the public wildcard certificate of
[localhost.direct](https://github.com/Upinel/localhost.direct), downloaded into `tmp/` and renewed when it is about
to expire. `*.localhost.direct` resolves to 127.0.0.1, so no hosts file changes are needed.

## Apps

| App | URL | In the cluster | Notes |
|---|---|---|---|
| `airflow` | https://airflow.localhost.direct | `airflow-api-server:8080` | Apache Airflow 3 (official chart, KubernetesExecutor, own PostgreSQL); login `airflow.user` / `airflow.password`; needs `s3`, `snowflake` (connection `snowflake_default`, needs `tls: true`) and `mysql` (connection `mysql_default`, DAG `mysql_to_snowflake`): task logs in bucket `airflow.logs_bucket`, DAGs from bucket `airflow.dags_bucket` (picked up within 30s), synced from [apps/airflow/dags](apps/airflow/dags) with the button *Sync DAGs* |
| `mysql` | https://ui-mysql.localhost.direct (phpMyAdmin) | `mysql:3306` | MySQL 8.0, database `mysql.database`, user `root` / `mysql.root_password`; button *Seed data* adds random rows to its tables `devices` and `events` |
| `rabbitmq` | https://ui-rabbitmq.localhost.direct (management UI) | `rabbitmq:5672` | login `rabbitmq.user` / `rabbitmq.password` |
| `s3` | https://s3.localhost.direct, https://ui-s3.localhost.direct (WebGUI) | `s3:8333` | Versity Gateway, bucket `s3.bucket` (more buckets: `bucket()`, a button to sync a folder into a bucket: `sync_button()`, both in [apps/s3/app.star](apps/s3/app.star)); keys `s3.access_key` / `s3.secret_key`; with `s3.enabled: false` only when selected or needed by another app |
| `snowflake` | https://snowflake.localhost.direct (API), https://ui-snowflake.localhost.direct (web UI) | `snowflake:8080` (HTTP) | Snowflake emulator [fakesnow](https://github.com/tekumara/fakesnow) (DuckDB), in-memory (data lost on restart); Snowflake connector with `host`, `port`, `protocol` and any `account`, `user`, `password` |
| `traefik` | | | ingress controller on localhost:80/443, the cluster's default IngressClass; resource `coredns` makes `*.localhost.direct` resolve to it in the cluster too, so pods reach apps at their public URLs |

The UIs of `mysql`, `rabbitmq`, `s3` and `snowflake` can be turned off with `<app>.ui: false` in the configuration.
Tilt shows each app's URLs as links.

## Adding an app

Create `apps/<name>/app.star` defining `app(cfg)`; the [Tiltfile](Tiltfile) loads it and calls `app(cfg)` when the app
runs. `app(cfg)` may return the resources it depends on (its `resource_deps`); the apps among them are deployed too.
Deploy with `lib.helm(cfg, '<name>', values, ...)` (see [lib/misc.star](lib/misc.star)): a local chart in
`apps/<name>/chart` by default, or a chart from a Helm repo with `chart`, `repo` and `version`. Get URLs with
`lib.url(cfg, '<host>')` (see [lib/domain.star](lib/domain.star)), and put settings into a `<name>` section of
`config.yaml`.
