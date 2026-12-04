# Local dev only. Tilt refuses non-local kube contexts by default; run with:
#   tilt up --context docker-desktop                  # everything
#   tilt up --context docker-desktop -- mysql s3      # only some resources (+ what they depend on)
# Change the selection of a running Tilt with: tilt args -- <resources>

######## Extensions

load('ext://namespace', 'namespace_create')
lib = load_dynamic('./lib/lib.star')['globals']

######## Configuration

cfg = lib.to_struct(
    lib.merge(
        read_yaml('config.yaml'),
        read_yaml('config.local.yaml', default={}) or {}))

######## Settings

version_settings(constraint='>=0.35.0')

update_settings(
    # first image pulls (seaweedfs, aws-cli) can be slow
    k8s_upsert_timeout_secs=240,
)

######## Main

# misc: non-app resources; app resources depend on namespace (see lib.helm)
namespace_create(cfg.namespace)
k8s_resource(new_name='namespace', objects=['%s:namespace' % cfg.namespace], labels=['misc'])

# every apps/<name>/app.star defines app(cfg), which deploys the app (with its Ingresses)
for file in sorted([f for f in listdir('apps', recursive=True) if os.path.basename(f) == 'app.star']):
    load_dynamic(file)['app'](cfg)

# always enabled: the ingress controller (an app, but no app depends on it)
misc = ['namespace', 'traefik']

config.define_string_list('to-run', args=True)
args = config.parse()
to_run = args.get('to-run', [])
if to_run:
    # Tilt enables the resources they depend on (resource_deps) itself
    config.set_enabled_resources(misc + to_run)
