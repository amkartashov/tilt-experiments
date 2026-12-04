# Generic Tilt/Helm helpers. Part of lib (merged into lib/lib.star globals).

load('ext://helm_resource', 'helm_resource')

def helm(cfg, name, values=None, chart=None, version=None, repo=None, namespace=None, values_files=[],
         resource_deps=None, labels=['apps'], **kwargs):
    """Wrapper around helm_resource (ext://helm_resource): install a chart as Helm release and Tilt resource <name> into
    namespace (default cfg.namespace; created if missing), depending on resource_deps and the namespace resource.
    chart: as in helm_resource, but defaults to apps/<name>/chart and a local path may be relative.
    values_files (paths relative to the Tiltfile) are passed with --values, then values (a dict) if given, as the
    generated values file tmp/helm/<name>.yaml (written only when it changes).
    Redeployed on changes of the local chart and the values files. Tilt labels: apps by default.
    kwargs go to helm_resource (e.g. links)."""

    deps = []
    chart = chart or 'apps/%s/chart' % name
    if os.path.exists(chart):
        chart = os.path.abspath(chart)
        deps += [chart]

    files = [os.path.abspath(f) for f in values_files]
    if values:
        generated = os.path.abspath('tmp/helm/%s.yaml' % name)
        local(['sh', '-c', 'mkdir -p "$(dirname "$0")"; t=$(mktemp); cat > "$t"; ' +
               'if cmp -s "$t" "$0"; then rm "$t"; else mv "$t" "$0"; fi', generated],
              stdin=str(encode_yaml(values)), quiet=True, echo_off=True)
        files.append(generated)

    deps += files

    flags = ['--create-namespace'] + (['--version', version] if version else []) + (['--repo', repo] if repo else [])
    for f in files:
        flags.extend(['--values', f])

    helm_resource(name, chart, namespace=namespace or cfg.namespace, flags=flags, deps=deps,
                  resource_deps=(resource_deps or []) + ['namespace'], labels=labels, **kwargs)

def merge(base, override):
    """Merges dict override into dict base, recursively (nested dicts are merged, other values replaced)."""
    result = dict(base)
    for k, v in override.items():
        if type(v) == 'dict' and type(result.get(k)) == 'dict':
            result[k] = merge(result[k], v)
        else:
            result[k] = v
    return result

def flatten(value):
    """Like Terraform's flatten(): the elements of list value, with nested lists (and tuples) replaced by their
    elements, recursively, e.g. [1, [2, [3]], []] -> [1, 2, 3]."""
    result = []
    for v in value:
        if type(v) in ('list', 'tuple'):
            result.extend(flatten(v))
        else:
            result.append(v)
    return result

def to_struct(value):
    """Converts value (a dict) and its values that are dicts to structs; dicts inside them stay dicts """
    return struct(**{k: struct(**v) if type(v) == 'dict' else v for k, v in value.items()})

globals = struct(
    helm=helm,
    flatten=flatten,
    to_struct=to_struct,
    merge=merge,
)
