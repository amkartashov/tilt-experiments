lib = load_dynamic('../../lib/lib.star')['globals']

def app(cfg):
    """With cfg.s3.enabled: S3 (Versity Gateway, bucket cfg.s3.bucket) and its WebGUI (cfg.s3.ui); see
    README.md."""
    if not cfg.s3.enabled:
        return
    ui = cfg.s3.ui
    s3_url = lib.url(cfg, 's3')
    ui_url = lib.url(cfg, 'ui-s3')
    lib.helm(cfg, 's3', {
        'accessKey': cfg.s3.access_key,
        'secretKey': cfg.s3.secret_key,
        'bucket': cfg.s3.bucket,
        'ui': ui,
        's3Url': s3_url,
        'uiUrl': ui_url,
    }, links=[s3_url] + ([ui_url] if ui else []))
