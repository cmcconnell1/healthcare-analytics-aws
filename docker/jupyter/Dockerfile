# Healthcare Analytics Jupyter Development Environment
# This Dockerfile creates a Jupyter environment with all necessary libraries
# for healthcare data analytics and machine learning development

FROM jupyter/scipy-notebook:latest

# Switch to root to install system packages
USER root

# Install system dependencies for healthcare analytics
RUN apt-get update && apt-get install -y \
    # Database connectivity tools
    postgresql-client \
    # Network tools for debugging
    curl \
    wget \
    # Text processing tools
    vim \
    nano \
    # Clean up apt cache to reduce image size
    && rm -rf /var/lib/apt/lists/*

# Switch back to jovyan user for Python package installation
USER jovyan

# Copy requirements file for Jupyter-specific packages
COPY docker/jupyter/requirements.txt /tmp/requirements.txt

# Install Python packages for healthcare analytics
RUN pip install --no-cache-dir -r /tmp/requirements.txt

# Install additional packages for development and visualization
RUN pip install --no-cache-dir \
    # Database connectivity
    psycopg2-binary \
    sqlalchemy \
    # AWS SDK and tools
    boto3 \
    awswrangler \
    # Data manipulation and analysis
    pandas \
    numpy \
    scipy \
    scikit-learn \
    # Visualization libraries
    matplotlib \
    seaborn \
    plotly \
    bokeh \
    # Statistical analysis
    statsmodels \
    # Healthcare-specific libraries
    great-expectations \
    dask[complete] \
    # Development tools
    ipywidgets \
    jupyterlab-git \
    jupyter-dash \
    # Object storage
    minio

# Install JupyterLab extensions for enhanced development experience
RUN jupyter labextension install --no-build \
    @jupyter-widgets/jupyterlab-manager \
    @jupyterlab/git \
    && jupyter lab build --minimize=False

# Create directories for healthcare analytics work
RUN mkdir -p /home/jovyan/work/notebooks \
    /home/jovyan/work/data \
    /home/jovyan/work/scripts \
    /home/jovyan/work/outputs

# Copy sample notebooks for healthcare analytics
COPY docker/jupyter/notebooks/ /home/jovyan/work/notebooks/

# Set up Jupyter configuration
COPY docker/jupyter/jupyter_lab_config.py /home/jovyan/.jupyter/

# Set working directory
WORKDIR /workspace

# Expose Jupyter port
EXPOSE 8888

# Start Jupyter Lab with healthcare analytics configuration
CMD ["start-notebook.sh", \
     "--NotebookApp.token='healthcare_dev_token'", \
     "--NotebookApp.password=''", \
     "--NotebookApp.allow_root=True", \
     "--ip=0.0.0.0", \
     "--port=8888", \
     "--no-browser"]