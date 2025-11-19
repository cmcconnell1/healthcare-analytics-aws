FROM python:3.13-slim

# Set environment variables
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PYTHONPATH=/app \
    UV_SYSTEM_PYTHON=1

# Install system dependencies and uv
RUN apt-get update && apt-get install -y \
    gcc \
    g++ \
    libpq-dev \
    curl \
    && rm -rf /var/lib/apt/lists/* \
    && curl -LsSf https://astral.sh/uv/install.sh | sh

# Add uv to PATH
ENV PATH="/root/.local/bin:$PATH"

# Create non-root user
RUN groupadd -r healthcare && useradd -r -g healthcare healthcare

# Set work directory
WORKDIR /app

# Copy requirements first for better layer caching
COPY requirements.txt .

# Install Python dependencies with uv
RUN uv pip install -r requirements.txt

# Copy project files
COPY . .

# Install the project in development mode
RUN uv pip install -e .

# Create directories for logs and temp files
RUN mkdir -p /app/logs /app/temp && \
    chown -R healthcare:healthcare /app

# Switch to non-root user
USER healthcare

# Health check
HEALTHCHECK --interval=30s --timeout=10s --start-period=60s --retries=3 \
    CMD python -c "import healthcare_analytics; print('Health check passed')" || exit 1

# Default command
CMD ["python", "-m", "healthcare_analytics.cli", "--help"]

# Labels for metadata
LABEL maintainer="Healthcare Analytics Team" \
      version="1.0.0" \
      description="Healthcare Data Analytics Pipeline" \
      org.opencontainers.image.source="https://github.com/company/healthcare-analytics"
