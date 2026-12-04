lib = load_dynamic('../../lib/lib.star')['globals']

def app(cfg):
    """S3 (Versity Gateway, bucket cfg.s3.bucket) and its WebGUI (cfg.s3.ui); see README.md. Deployed by default
    with cfg.s3.enabled, otherwise only when selected or needed by another app (Tiltfile)."""
    ui = cfg.s3.ui
    s3_url = lib.url(cfg, 's3')
    ui_url = lib.url(cfg, 'ui-s3')
    lib.helm(cfg, 's3', {
        'accessKey': cfg.s3.access_key,
        'secretKey': cfg.s3.secret_key,
        'ui': ui,
        's3Url': s3_url,
        'uiUrl': ui_url,
    }, links=[s3_url] + ([ui_url] if ui else []))
    bucket(cfg, cfg.s3.bucket)

def bucket(cfg, name):
    """Creates S3 bucket <name> if missing, with Tilt resource s3-bucket-<name> (depends on s3), by running the
    versitygw admin CLI in the s3 pod. For other apps: load_dynamic('../s3/app.star')['bucket'](cfg, name). Returns
    the resource names to add to the caller's resource_deps."""
    resource = 's3-bucket-%s' % name
    # in the pod: the admin API is served on the S3 port, the root account is the admin
    create = '''
        export ADMIN_ACCESS_KEY="$ROOT_ACCESS_KEY" ADMIN_SECRET_KEY="$ROOT_SECRET_KEY"
        export ADMIN_ENDPOINT_URL=http://localhost:8333
        if versitygw admin list-buckets | awk 'NR > 2 {print $1}' | grep -qxF "$1"; then
            echo "bucket $1 already exists"
        else
            versitygw admin create-bucket --owner "$ROOT_ACCESS_KEY" --bucket "$1" && echo "bucket $1 created"
        fi
    '''
    # $1: kube context, $2: namespace, $3: bucket
    local_resource(resource, cmd=['sh', '-c', '''
        set -e
        kubectl --context "$1" -n "$2" rollout status deploy/s3 --timeout=240s
        kubectl --context "$1" -n "$2" exec deploy/s3 -c versitygw -- sh -c "$0" create "$3"
    ''', create, k8s_context(), cfg.namespace, name], resource_deps=['s3'], labels=['buckets'])
    return [resource]
