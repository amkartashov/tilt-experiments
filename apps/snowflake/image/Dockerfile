FROM python:3.13-slim
RUN pip install --no-cache-dir "fakesnow[server]==0.13.2"
# in-memory databases (the server has no database path), lost on restart
# the server stops on SIGINT only (as PID 1 it would ignore SIGTERM until killed)
STOPSIGNAL SIGINT
CMD ["fakesnow", "--server", "--host", "0.0.0.0", "--port", "8080"]
