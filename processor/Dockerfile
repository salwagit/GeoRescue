FROM python:3.12-slim
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
WORKDIR /app
COPY requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt
COPY consumer.py ./consumer.py
COPY test_consumer.py ./test_consumer.py
RUN addgroup --system georescue && adduser --system --ingroup georescue georescue
USER georescue
CMD ["python","consumer.py"]
