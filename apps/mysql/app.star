lib = load_dynamic('../../lib/lib.star')['globals']

def app(cfg):
    """MySQL (database cfg.mysql.database) and phpMyAdmin (cfg.mysql.ui); see README.md."""
    ui = cfg.mysql.ui
    ui_url = lib.url(cfg, 'ui-mysql')
    lib.helm(cfg, 'mysql', {
        'rootPassword': cfg.mysql.root_password,
        'database': cfg.mysql.database,
        'ui': ui,
        'uiUrl': ui_url,
    }, links=[ui_url] if ui else [])
