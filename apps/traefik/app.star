lib = load_dynamic('../../lib/lib.star')['globals']

def app(cfg):
    """Ingress controller Traefik on localhost:80/443, the cluster's default IngressClass, with the *.localhost.direct
    certificate as its default (cfg.tls); always enabled (Tiltfile)."""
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
