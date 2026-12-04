"""Copies every table of the MySQL database of the connection mysql_default (its schema) into
the Snowflake database of the same name (schema PUBLIC) of the connection snowflake_default:
one task per table, each table replaced by a full copy."""

from airflow.sdk import dag, task

MYSQL_CONN_ID = 'mysql_default'
SNOWFLAKE_CONN_ID = 'snowflake_default'
SNOWFLAKE_SCHEMA = 'PUBLIC'
BATCH_SIZE = 10_000

# MySQL data type -> Snowflake type; others (text, enum, set, json, ...) -> VARCHAR
TYPES = {
    **dict.fromkeys(['tinyint', 'smallint', 'mediumint', 'int', 'bigint', 'year', 'bit'],
                    'NUMBER(38,0)'),
    **dict.fromkeys(['float', 'double'], 'FLOAT'),
    'date': 'DATE', 'datetime': 'TIMESTAMP_NTZ', 'timestamp': 'TIMESTAMP_NTZ', 'time': 'TIME',
    **dict.fromkeys(['binary', 'varbinary', 'tinyblob', 'blob', 'mediumblob', 'longblob'],
                    'BINARY'),
}


def snowflake_type(data_type, precision, scale):
    """Snowflake type of a MySQL column."""
    if data_type in ('decimal', 'numeric'):
        return f'NUMBER({precision},{scale})'
    return TYPES.get(data_type, 'VARCHAR')


def quote(name):
    """Snowflake identifier: upper case (as unquoted ones), quoted (reserved words)."""
    escaped = name.upper().replace('"', '""')
    return f'"{escaped}"'


@dag(schedule=None, tags=['sync'])
def mysql_to_snowflake():
    """MySQL -> Snowflake, full copy of every table."""

    @task
    def tables():
        """Tables of the MySQL database."""
        from airflow.providers.mysql.hooks.mysql import MySqlHook

        hook = MySqlHook(mysql_conn_id=MYSQL_CONN_ID)
        return [row[0] for row in hook.get_records(
            "select table_name from information_schema.tables "
            "where table_schema = database() and table_type = 'BASE TABLE' order by table_name")]

    @task(map_index_template='{{ table }}')
    def copy(table):
        """Replaces the Snowflake table by the rows of the MySQL table, in batches."""
        from airflow.providers.mysql.hooks.mysql import MySqlHook
        from airflow.providers.snowflake.hooks.snowflake import SnowflakeHook

        mysql = MySqlHook(mysql_conn_id=MYSQL_CONN_ID)
        database = mysql.get_connection(MYSQL_CONN_ID).schema
        columns = mysql.get_records(
            "select column_name, data_type, numeric_precision, numeric_scale "
            "from information_schema.columns where table_schema = database() and table_name = %s "
            "order by ordinal_position", parameters=(table,))
        # BIT values come as bytes
        bits = [i for i, (_, data_type, _, _) in enumerate(columns) if data_type == 'bit']

        schema = f'{quote(database)}.{quote(SNOWFLAKE_SCHEMA)}'
        target = f'{schema}.{quote(table)}'
        definitions = ', '.join(f'{quote(name)} {snowflake_type(data_type, precision, scale)}'
                                for name, data_type, precision, scale in columns)
        insert = f'insert into {target} values ({", ".join(["%s"] * len(columns))})'
        select = f'select {", ".join(f"`{c[0]}`" for c in columns)} from `{table}`'

        copied = 0
        snowflake = SnowflakeHook(snowflake_conn_id=SNOWFLAKE_CONN_ID).get_conn()
        with snowflake, snowflake.cursor() as dst, mysql.get_conn().cursor() as src:
            dst.execute(f'create database if not exists {quote(database)}')
            dst.execute(f'create schema if not exists {schema}')
            dst.execute(f'create or replace table {target} ({definitions})')
            src.execute(select)
            while rows := src.fetchmany(BATCH_SIZE):
                if bits:
                    rows = [tuple(int.from_bytes(v, 'big') if i in bits and v is not None else v
                                  for i, v in enumerate(row)) for row in rows]
                dst.executemany(insert, rows)
                copied += len(rows)
        print(f'copied {copied} rows of {database}.{table} to {target}')

    copy.expand(table=tables())


mysql_to_snowflake()
