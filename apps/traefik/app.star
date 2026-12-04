lib = load_dynamic('../../lib/lib.star')['globals']

def app(cfg):
    """Ingress controller Traefik on localhost:80/443, the cluster's default IngressClass, with the *.localhost.direct
    certificate as its default (cfg.tls); always enabled (Tiltfile). Resource coredns: *.localhost.direct resolves to
    Traefik in the cluster too, so pods reach the apps at their public URLs."""
    values = {}
    if cfg.tls:
        values = {
            'extraObjects': [{
                'apiVersion': 'v1',
                'kind': 'Secret',
                'metadata': {'name': 'default-tls'},
                'type': 'kubernetes.io/tls',
                'stringData': lib.certificate(),
            }],
            'tlsStore': {'default': {'defaultCertificate': {'secretName': 'default-tls'}}},
        }
    lib.helm(cfg, 'traefik', values, chart='traefik', repo='https://traefik.github.io/charts', version='42.4.1',
             namespace='traefik', values_files=['apps/traefik/values.yaml'], labels=['misc'])

    # CoreDNS of the cluster: rule (marked, replaced if changed) rewriting <name>.localhost.direct to the Traefik
    # Service, inserted before the kubernetes plugin; CoreDNS restarted to apply it at once
    rule = ('rewrite name regex (.+)\\.localhost\\.direct\\.? traefik.traefik.svc.cluster.local answer auto ' +
            '# tilt: *.localhost.direct -> traefik')
    local_resource('coredns', cmd=['sh', '-c', '''
        set -e
        kubectl="kubectl --context $0 -n kube-system"
        old=$($kubectl get configmap coredns -o jsonpath='{.data.Corefile}')
        new=$(printf '%s\\n' "$old" | rule="$1" awk '
            /# tilt: / { next }
            /^ *kubernetes cluster.local/ && !done { print "    " ENVIRON["rule"]; done = 1 }
            { print }')
        if [ "$new" = "$old" ]; then
            echo "CoreDNS: rule up to date"
            exit 0
        fi
        $kubectl create configmap coredns --from-literal=Corefile="$new" --dry-run=client -o yaml |
            $kubectl replace -f -
        $kubectl rollout restart deployment coredns
        $kubectl rollout status deployment coredns --timeout=120s
        echo "CoreDNS: rule applied"
    ''', k8s_context(), rule], resource_deps=['traefik'], labels=['misc'])
