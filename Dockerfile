# Start from a small ready-made Python image
FROM python:3.12-slim
# Work inside /app in the container
WORKDIR /app
# Install the libraries listed in requirements.txt
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
# Copy the app code in
COPY . .
# The app listens on port 8090
EXPOSE 8090
# Start the web server: 1 worker process keeps the database simple and safe, and 8 threads let several
# people (and idle browser connections) use it at once
CMD ["gunicorn", "--bind", "0.0.0.0:8090", "--workers", "1", "--threads", "8", "app:app"]
