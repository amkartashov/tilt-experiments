FROM python:3.13-slim
RUN pip install --no-cache-dir streamlit==1.68.0 snowflake-connector-python==5.2.0
WORKDIR /app
COPY app.py .
CMD ["streamlit", "run", "app.py", "--server.address=0.0.0.0", "--server.port=8501", "--server.headless=true", \
     "--browser.gatherUsageStats=false"]
