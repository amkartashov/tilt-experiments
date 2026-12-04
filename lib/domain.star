# The local domain *.localhost.direct (resolves to 127.0.0.1): hostnames, URLs, the certificate. Part of lib (merged
# into lib/lib.star globals: lib.hostname(), lib.url(), lib.certificate()).

def hostname(host):
    """Full hostname of a host behind the ingress controller, e.g. hostname('s3') -> s3.localhost.direct."""
    return host + '.localhost.direct'

def url(cfg, host):
    """URL of a host behind the ingress controller, e.g. url(cfg, 's3') -> https://s3.localhost.direct (http without
    cfg.tls)."""
    return '%s://%s' % ('https' if cfg.tls else 'http', hostname(host))

def certificate():
    """Download the public wildcard certificate for *.localhost.direct (resolves to 127.0.0.1) from
    https://get.localhost.direct, option "B. Public CA Certificate" (renewed upstream about every 60 days), into tmp/
    if missing or expiring within 7 days. Returns the data of a kubernetes.io/tls Secret: {'tls.crt': ..., 'tls.key':
    ...}."""
    dir = 'tmp'
    download = """
        set -e
        mkdir -p {dir}
        if [ -f {dir}/tls.crt ] && openssl x509 -checkend 604800 -noout -in {dir}/tls.crt > /dev/null; then
          exit 0
        fi
        echo "downloading *.localhost.direct certificate"
        tmp=$(mktemp -d)
        trap 'rm -rf "$tmp"' EXIT
        curl -sSfL https://aka.re/localhost -o "$tmp/cert.zip"
        unzip -q -o -P 'IWillNotPutKeyFileInPublicAccessiblePlace.X1YKK' "$tmp/cert.zip" -d "$tmp"
        for f in localhost.direct.OPEN.crt localhost.direct.OPEN.key; do
          [ -f "$tmp/$f" ] || {{ echo "$f not found in bundle, check https://github.com/Upinel/localhost.direct" >&2; exit 1; }}
        done
        openssl x509 -checkend 0 -noout -in "$tmp/localhost.direct.OPEN.crt" > /dev/null \\
          || {{ echo "downloaded certificate is expired, check https://github.com/Upinel/localhost.direct" >&2; exit 1; }}
        cp "$tmp/localhost.direct.OPEN.crt" {dir}/tls.crt
        cp "$tmp/localhost.direct.OPEN.key" {dir}/tls.key
        chmod 600 {dir}/tls.key
        """
    local(download.format(dir=dir), quiet=True, echo_off=True)
    return {'tls.crt': str(read_file(dir + '/tls.crt')), 'tls.key': str(read_file(dir + '/tls.key'))}

globals = struct(
    hostname=hostname,
    url=url,
    certificate=certificate,
)
