# Imagen base ligera de Python 3.11 para despliegue reproducible en Cloud
FROM python:3.11-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PORT=8000

WORKDIR /app

# Dependencias del sistema para compilación y conectividad SSL con PostgreSQL
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# Instalar dependencias Python
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Copiar código de la aplicación y artefactos del modelo ML
COPY app/ ./app/
COPY ml_models/ ./ml_models/

EXPOSE 8000

# Arranque del servidor ASGI Uvicorn usando el puerto asignado por el proveedor Cloud
CMD ["sh", "-c", "uvicorn app.main:app --host 0.0.0.0 --port ${PORT:-8000}"]
