lib = load_dynamic('../../lib/lib.star')['globals']

def app(cfg):
    """RabbitMQ and its management UI (cfg.rabbitmq.ui); see README.md."""
    ui = cfg.rabbitmq.ui
    ui_url = lib.url(cfg, 'ui-rabbitmq')
    lib.helm(cfg, 'rabbitmq', {
        'user': cfg.rabbitmq.user,
        'password': cfg.rabbitmq.password,
        'ui': ui,
        'uiUrl': ui_url,
    }, links=[ui_url] if ui else [])
