load('ext://uibutton', 'cmd_button', 'text_input')
lib = load_dynamic('../../lib/lib.star')['globals']

def app(cfg):
    """MySQL (database cfg.mysql.database) and phpMyAdmin (cfg.mysql.ui); see README.md. Button "Seed data": random
    test data in that database."""
    ui = cfg.mysql.ui
    ui_url = lib.url(cfg, 'ui-mysql')
    lib.helm(cfg, 'mysql', {
        'rootPassword': cfg.mysql.root_password,
        'database': cfg.mysql.database,
        'ui': ui,
        'uiUrl': ui_url,
    }, links=[ui_url] if ui else [])

    # tables devices and events (created if missing) get @rows random devices with 10 random events each
    seed = '''
        create table if not exists devices (
            id int auto_increment primary key,
            name varchar(64) not null,
            status enum('new', 'online', 'offline', 'failed') not null,
            firmware varchar(16),
            price decimal(10, 2),
            active bit(1) not null,
            attrs json,
            created_at datetime(3) not null
        );
        create table if not exists events (
            id bigint auto_increment primary key,
            device_id int not null,
            type varchar(32) not null,
            value double,
            created_at datetime(3) not null,
            index (device_id)
        );
        set session cte_max_recursion_depth = 10000000;
        set @last = (select coalesce(max(id), 0) from devices);
        insert into devices (name, status, firmware, price, active, attrs, created_at)
            with recursive seq (n) as (select 1 union all select n + 1 from seq where n < @rows)
            select concat('device-', lpad(floor(rand() * 1000000), 6, '0')),
                   elt(1 + floor(rand() * 4), 'new', 'online', 'offline', 'failed'),
                   concat('1.', floor(rand() * 10), '.', floor(rand() * 10)),
                   if(rand() < 0.1, null, round(rand() * 1000, 2)),
                   rand() < 0.8,
                   json_object('region', elt(1 + floor(rand() * 3), 'eu', 'us', 'apac')),
                   now(3) - interval floor(rand() * 365 * 24 * 3600) second
            from seq;
        insert into events (device_id, type, value, created_at)
            with recursive seq (n) as (select 1 union all select n + 1 from seq where n < 10)
            select devices.id,
                   elt(1 + floor(rand() * 3), 'heartbeat', 'update', 'error'),
                   if(rand() < 0.2, null, rand() * 100),
                   now(3) - interval floor(rand() * 30 * 24 * 3600) second
            from devices cross join seq where devices.id > @last;
        select 'devices' as `table`, count(*) as `rows` from devices
            union all select 'events', count(*) from events;
    '''
    # $0: kube context, $1: namespace, $2: database, $3: SQL; ROWS from the input
    cmd_button('mysql-seed', resource='mysql', text='Seed data', icon_name='add_circle', inputs=[
        text_input('ROWS', label='Devices to add (with 10 events each)', default='1000'),
    ], argv=['sh', '-c', '''
        set -e
        case "$ROWS" in ''|*[!0-9]*) echo "ROWS must be a number: $ROWS" >&2; exit 1;; esac
        echo "adding $ROWS devices and $((ROWS * 10)) events to database $2"
        kubectl --context "$0" -n "$1" exec deploy/mysql -c mysql -- sh -c '
            printf "set @rows = %s;\\n%s" "$1" "$3" | mysql -uroot -p"$MYSQL_ROOT_PASSWORD" -t "$2" 2>&1 |
                grep -v "Using a password on the command line"
        ' seed "$ROWS" "$2" "$3"
    ''', k8s_context(), cfg.namespace, cfg.mysql.database, seed])
