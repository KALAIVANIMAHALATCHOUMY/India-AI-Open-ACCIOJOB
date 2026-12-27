FROM python:3.12-slim
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 PIP_NO_CACHE_DIR=1
WORKDIR /app
COPY requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt
COPY main.py evals.py ./
COPY dataset ./dataset
RUN mkdir -p /data && useradd --system --uid 10001 genie && chown -R genie:genie /app /data
USER genie
ENV APP_ENV=production TWIGGY_DB=/data/twiggy.sqlite3
EXPOSE 8000
CMD ["uvicorn","main:app","--host","0.0.0.0","--port","8000","--workers","1","--proxy-headers"]
