FROM python:3.12-slim

WORKDIR /app

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    libpq-dev \
    libgomp1 \
    && rm -rf /var/lib/apt/lists/*

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY . .

EXPOSE 8000

CMD ["sh", "-c", "mkdir -p /app/media/profiles && if echo \"$DATABASE_URL\" | grep -q \"^postgresql\"; then alembic upgrade head; fi && python -m scripts.seed_demo && exec uvicorn app.main:app --host 0.0.0.0 --port ${PORT:-8000}"]
