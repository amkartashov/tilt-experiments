lib = load_dynamic('../../lib/lib.star')['globals']

def app(cfg):
    """Snowflake emulator fakesnow (in-memory, any account, user and password) and its web UI (cfg.snowflake.ui, a
    Streamlit app); see README.md."""
    ui = cfg.snowflake.ui
    url = lib.url(cfg, 'snowflake')
    ui_url = lib.url(cfg, 'ui-snowflake')
    images = ['fakesnow']
    image_keys = [('image.repository', 'image.tag')]
    docker_build('fakesnow', 'apps/snowflake/image')
    if ui:
        docker_build('snowflake-ui', 'apps/snowflake/ui')
        images.append('snowflake-ui')
        image_keys.append(('uiImage.repository', 'uiImage.tag'))
    lib.helm(cfg, 'snowflake', {'url': url, 'ui': ui, 'uiUrl': ui_url}, image_deps=images, image_keys=image_keys,
             links=[ui_url] if ui else [])
