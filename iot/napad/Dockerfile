FROM python:3.12-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY napad.py .
# -u: ispis se odmah vidi u "docker compose logs"
ENTRYPOINT ["python", "-u", "napad.py"]
