"""Web UI for the Snowflake emulator (fakesnow, at the URL SNOWFLAKE_URL): browse databases, schemas and tables in the
sidebar, run SQL (several statements separated by ;)."""

import os
from urllib.parse import urlsplit

import pandas as pd
import snowflake.connector
import streamlit as st

st.set_page_config(page_title='Snowflake (fakesnow)', layout='wide')


@st.cache_resource
def connection():
    # fakesnow accepts any account, user and password
    url = urlsplit(os.environ.get('SNOWFLAKE_URL', 'http://snowflake:8080'))
    return snowflake.connector.connect(
        account='fakesnow', user='ui', password='ui', protocol=url.scheme, host=url.hostname,
        port=url.port or (443 if url.scheme == 'https' else 80),
        session_parameters={'CLIENT_OUT_OF_BAND_TELEMETRY_ENABLED': False})


def execute(sql):
    """Runs the statements in sql, returns [(statement, DataFrame or None, row count)]. Reconnects once, as the
    session is lost when fakesnow restarts."""
    for attempt in (1, 2):
        try:
            results = []
            for cur in connection().execute_string(sql):
                df = pd.DataFrame(cur.fetchall(), columns=[d[0] for d in cur.description]) if cur.description else None
                results.append((cur.query, df, cur.rowcount))
            return results
        except snowflake.connector.errors.Error:
            if attempt == 2:
                raise
            connection.clear()


def names(sql):
    """The column "name" of a SHOW statement."""
    df = execute(sql)[0][1]
    return [] if df is None or df.empty else df['name'].tolist()


def select_table(table):
    st.session_state.sql = 'select * from %s limit 100' % table
    st.session_state.run = True


sql = st.text_area('SQL', key='sql', height=160, placeholder='create database db1; ...')
if st.button('Run', key='execute', type='primary') or st.session_state.pop('run', False):
    try:
        for statement, df, count in execute(sql):
            st.code(statement, language='sql')
            if df is not None:
                st.dataframe(df, hide_index=True)
                st.caption('%d rows' % len(df))
            else:
                st.caption('%s rows affected' % count)
    except snowflake.connector.errors.Error as e:
        st.error(e)

# sidebar (after running the SQL, to show what it created): databases -> schemas -> tables (a click selects its
# first 100 rows)
with st.sidebar:
    st.header('Snowflake (fakesnow)')
    try:
        database = st.selectbox('Database', names('show databases'))
        schema = database and st.selectbox(
            'Schema', [s for s in names('show schemas in database %s' % database) if s != 'information_schema'])
        if schema:
            st.subheader('Tables')
            for table in names('show tables in %s.%s' % (database, schema)):
                full = '%s.%s.%s' % (database, schema, table)
                st.button(table, key=full, on_click=select_table, args=(full,), use_container_width=True)
    except snowflake.connector.errors.Error as e:
        st.error(e)
