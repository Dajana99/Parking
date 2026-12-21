FROM python:3.12-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY simulator.py .
# -u: ispis se odmah vidi u "docker compose logs"
ENTRYPOINT ["python", "-u", "simulator.py"]
