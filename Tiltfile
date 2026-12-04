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

# every apps/<name>/app.star defines app(cfg), which deploys the app and may return the names of the resources it
# depends on (resource_deps)
app_names = sorted([os.path.basename(os.path.dirname(f)) for f in listdir('apps', recursive=True)
                    if os.path.basename(f) == 'app.star' and
                    os.path.dirname(os.path.dirname(f)) == os.path.abspath('apps')])

config.define_string_list('to-run', args=True)
args = config.parse()

to_run = args.get('to-run', [])
for app in to_run:
    if app not in app_names:
        fail('unknown app %s, apps: %s' % (app, ', '.join(app_names)))

def app_disabled(app):
    """app is disabled only if cfg.<app>.enabled is false"""
    return (hasattr(cfg, app)
            and type(getattr(cfg, app)) == 'struct'
            and getattr(getattr(cfg, app), 'enabled', True) == False)

# deployed: traefik (no app depends on it),
# the selected apps (default: those not disabled) and,
# repeatedly, the apps the deployed ones depend on
apps = {}  # deployed app -> its resource_deps

new_apps = set(['traefik'] + (to_run or [a for a in app_names if not app_disabled(a)]))
for _ in app_names:  # every round deploys at least one more app
    for app in new_apps:
        apps[app] = load_dynamic('apps/%s/app.star' % app)['app'](cfg) or []
    # apps among the resource_deps of the deployed ones, not deployed yet
    new_apps = set([d for d in lib.flatten(apps.values()) if d in app_names and d not in apps])
    if not new_apps:
        break
