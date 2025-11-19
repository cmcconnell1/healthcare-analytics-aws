#!/bin/bash

# Development Environment Setup Script for Healthcare Analytics
# Uses uv for fast, reliable Python package management

set -e

echo "Setting up Python development environment with uv..."

# Detect OS
OS="$(uname -s)"
echo "Detected OS: $OS"

# Check if uv is installed
if ! command -v uv &> /dev/null; then
    echo "uv not found. Installing uv..."
    curl -LsSf https://astral.sh/uv/install.sh | sh

    # Add uv to PATH for current session
    export PATH="$HOME/.local/bin:$PATH"

    if ! command -v uv &> /dev/null; then
        echo "Error: uv installation failed. Please install manually from https://docs.astral.sh/uv/"
        exit 1
    fi
fi

echo "uv version: $(uv --version)"

# macOS-specific setup
if [ "$OS" = "Darwin" ]; then
    echo "Setting up macOS development environment..."

    # Check for Xcode Command Line Tools
    if ! xcode-select -p &> /dev/null; then
        echo "Installing Xcode Command Line Tools (required for compiling packages)..."
        xcode-select --install
        echo "Please run this script again after Xcode Command Line Tools installation completes."
        exit 1
    fi

    # Check for Homebrew and install if needed
    if ! command -v brew &> /dev/null; then
        echo "Homebrew not found. Installing Homebrew..."
        /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    fi

    # Install required system dependencies for macOS
    echo "Installing system dependencies via Homebrew..."
    brew install postgresql libpq pkg-config || true

    # Set environment variables for PostgreSQL on macOS
    export LDFLAGS="-L$(brew --prefix)/lib"
    export CPPFLAGS="-I$(brew --prefix)/include"
    export PKG_CONFIG_PATH="$(brew --prefix)/lib/pkgconfig"
    export PATH="$(brew --prefix)/bin:$PATH"

    echo "macOS setup completed."
fi

# Create virtual environment with uv
echo "Creating Python virtual environment with uv..."
uv venv --python 3.13 .venv

# Activate virtual environment
echo "Activating virtual environment..."
source .venv/bin/activate

# Install dependencies with uv
if [ -f "requirements.txt" ]; then
    echo "Installing Python dependencies with uv..."
    uv pip install -r requirements.txt
fi

if [ -f "requirements-dev.txt" ]; then
    echo "Installing development dependencies with uv..."
    uv pip install -r requirements-dev.txt
fi

# Install package in development mode
if [ -f "setup.py" ] || [ -f "pyproject.toml" ]; then
    echo "Installing package in development mode..."
    uv pip install -e .
fi

# Install pre-commit hooks if available
if [ -f ".pre-commit-config.yaml" ]; then
    echo "Installing pre-commit hooks..."
    pre-commit install || echo "Note: pre-commit not available, skipping hook installation"
fi

echo ""
echo "Development environment setup completed!"
echo "To activate: source .venv/bin/activate"
echo "To deactivate: deactivate"
echo ""
echo "Quick start commands:"
echo "  uv pip install <package>     - Install a package"
echo "  uv pip list                  - List installed packages"
echo "  pip-audit --desc             - Check for vulnerabilities"
echo "  pytest tests/                - Run tests"
