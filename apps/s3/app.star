load('ext://uibutton', 'cmd_button')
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

def sync_button(cfg, resource, dir, bucket, text, exclude=[]):
    """Adds button <text> to Tilt resource <resource> that mirrors the local folder dir into S3 bucket <bucket>: copies
    new and changed files, deletes the others. exclude: patterns of files and folders to skip (as tar --exclude, e.g.
    '*.pyc'), deleted from the bucket. For other apps: load_dynamic('../s3/app.star')['sync_button'](cfg, ...)."""
    # in the pod, with the posix backend the bucket is the directory /data/<bucket> and objects are files in it; files
    # are moved into place from a temporary directory in the gateway's .sgwtmp (same filesystem, hidden from listings)
    # and touched, so that readers comparing modification times (e.g. Airflow's S3 DAG bundle) see them as new
    mirror = """
        set -e
        b=/data/$1
        mkdir -p "$b/.sgwtmp"
        tmp=$(mktemp -d -p "$b/.sgwtmp")
        trap 'rm -rf "$tmp"' EXIT
        mkdir "$tmp/files"
        tar -x -C "$tmp/files"
        cd "$tmp/files"
        find . -type f > "$tmp/list"
        while read -r f; do
            if ! cmp -s "$f" "$b/$f"; then
                mkdir -p "$b/$(dirname "$f")"
                touch "$f"
                mv "$f" "$b/$f"
                echo "copied ${f#./}"
            fi
        done < "$tmp/list"
        cd "$b"
        find . -path ./.sgwtmp -prune -o -type f -print | while read -r f; do
            if ! grep -qxF "$f" "$tmp/list"; then
                rm "$f"
                echo "deleted ${f#./}"
            fi
        done
        find . -mindepth 1 -path ./.sgwtmp -prune -o -type d -empty -print -delete > /dev/null
        echo "bucket $1 in sync: $(wc -l < "$tmp/list") files"
    """
    # $1: kube context, $2: namespace, $3: folder, $4: bucket, then the tar options --exclude=<pattern>
    cmd_button('%s-sync-%s' % (resource, bucket), resource=resource, text=text, icon_name='sync', argv=['sh', '-c', """
        set -e
        context=$1 namespace=$2 dir=$3 bucket=$4
        shift 4
        tar -c -C "$dir" "$@" . |
            kubectl --context "$context" -n "$namespace" exec -i deploy/s3 -c versitygw -- sh -c "$0" sync "$bucket"
    """, mirror, k8s_context(), cfg.namespace, dir, bucket] + ['--exclude=%s' % p for p in exclude])
