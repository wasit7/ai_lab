#!/bin/bash

# Exit immediately if a command exits with a non-zero status
set -e

# ==========================================
# Variables & Environment
# ==========================================
DEPLOY_DIR="ai-gateway-deployment"
CONFIG_FILE="litellm_config.yaml"
COMPOSE_FILE="docker-compose.yml"
ENV_FILE=".env"
DOCKERFILE_JUPYTER="Dockerfile.jupyter"

# Using 'gemma4' and 'gpt-oss' models for Ollama
OLLAMA_MODELS=("gemma4" "gpt-oss")

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

echo -e "${GREEN}=== LiteLLM + Ollama + Gemini + DSPy/Jupyter Deployment v3.2 ===${NC}"

# ==========================================
# 1. Prerequisite Dependency Checklist
# ==========================================
echo -e "\n${YELLOW}Running Prerequisite Checks...${NC}"

# FIX v3.2: Removed 'awk' requirement. Kept essential host tools.
for cmd in curl docker; do
    if ! command -v $cmd &> /dev/null; then
        echo -e "${RED}[ERROR] '$cmd' is not installed. Please install it first.${NC}"
        exit 1
    fi
done
echo -e "${GREEN}[OK] curl and docker are installed.${NC}"

if ! docker compose version &> /dev/null; then
    echo -e "${RED}[ERROR] Docker Compose v2 is not installed.${NC}"
    exit 1
fi
echo -e "${GREEN}[OK] Docker Compose plugin is installed.${NC}"

if ! command -v nvidia-smi &> /dev/null; then
    echo -e "${RED}[ERROR] nvidia-smi not found. NVIDIA drivers are required.${NC}"
    exit 1
fi

if ! docker info | grep -i "Runtimes.*nvidia" &> /dev/null; then
    echo -e "${RED}[ERROR] NVIDIA Container Toolkit is not configured in Docker.${NC}"
    exit 1
fi
echo -e "${GREEN}[OK] NVIDIA GPU & Container Toolkit detected.${NC}"

# ==========================================
# 2. Key Management & Environment Setup
# ==========================================
echo -e "\n${YELLOW}Setting up Environment & API Keys...${NC}"

mkdir -p "$DEPLOY_DIR"
cd "$DEPLOY_DIR"

if [ -z "$GEMINI_API_KEY" ]; then
    echo -ne "${YELLOW}GEMINI_API_KEY environment variable is not set. Enter it now: ${NC}"
    read -r input_api_key
    if [ -z "$input_api_key" ]; then
        echo -e "${RED}[ERROR] API Key is required for the Gemini endpoint.${NC}"
        exit 1
    fi
    export GEMINI_API_KEY="$input_api_key"
fi

# Auto-generate a secure Master Key for LiteLLM & Jupyter
if [ ! -f "$ENV_FILE" ]; then
    echo "GEMINI_API_KEY=${GEMINI_API_KEY}" > "$ENV_FILE"
    GENERATED_MASTER_KEY="sk-gateway-$(head -c 12 /dev/urandom | od -A n -t x1 | tr -d ' \n')"
    echo "LITELLM_MASTER_KEY=${GENERATED_MASTER_KEY}" >> "$ENV_FILE"
    echo -e "${GREEN}[OK] Generated secure .env file with API keys.${NC}"
else
    echo -e "${GREEN}[OK] .env file already exists. Skipping key generation.${NC}"
fi

# Force export of all variables in .env so docker compose sees them reliably
set -a
source "$ENV_FILE"
set +a

# ==========================================
# 3. Configuration & Files Generation
# ==========================================
echo -e "\n${YELLOW}Generating System Files...${NC}"

# Generate litellm_config.yaml
cat > "$CONFIG_FILE" <<EOF
model_list:
  - model_name: gemma4
    litellm_params:
      model: ollama/gemma4
      api_base: "http://ollama:11434"
  - model_name: gpt-oss
    litellm_params:
      model: ollama/gpt-oss
      api_base: "http://ollama:11434"
  - model_name: gemini-pro
    litellm_params:
      model: gemini/gemini-1.5-pro
      api_key: os.environ/GEMINI_API_KEY

router_settings:
  fallbacks:
    - {"gemma4": ["gemini-pro"]}
    - {"gpt-oss": ["gemini-pro"]}

litellm_settings:
  cache: true
  cache_params:
    type: redis
    host: redis
    port: 6379
EOF

# Generate custom Dockerfile for Jupyter + DSPy
# FIX v3.2: Removed unnecessary root apt-get steps to keep image clean and stable.
cat > "$DOCKERFILE_JUPYTER" <<EOF
FROM jupyter/base-notebook:latest
# Ensure stable openai client version alongside DSPy
RUN pip install --no-cache-dir dspy-ai "openai>=1.0.0" requests
EOF

# Generate docker-compose.yml
cat > "$COMPOSE_FILE" <<EOF
services:
  redis:
    image: redis:alpine
    container_name: redis_cache
    restart: unless-stopped

  ollama:
    image: ollama/ollama:latest
    container_name: ollama_server
    restart: unless-stopped
    ports:
      - "11434:11434"
    volumes:
      - ollama_storage:/root/.ollama
    deploy:
      resources:
        reservations:
          devices:
            - driver: nvidia
              count: all
              capabilities: [gpu]

  litellm:
    image: ghcr.io/berriai/litellm:main-latest
    container_name: litellm_proxy
    restart: unless-stopped
    ports:
      - "4000:4000"
    env_file:
      - .env
    volumes:
      - ./${CONFIG_FILE}:/app/config.yaml
    command: --config /app/config.yaml
    depends_on:
      - ollama
      - redis

  jupyter:
    build:
      context: .
      dockerfile: ${DOCKERFILE_JUPYTER}
    container_name: jupyter_dspy
    restart: unless-stopped
    ports:
      - "8888:8888"
    environment:
      - JUPYTER_TOKEN=\${LITELLM_MASTER_KEY} 
      - LITELLM_API_KEY=\${LITELLM_MASTER_KEY}
    volumes:
      - ./notebooks:/home/jovyan/work
    depends_on:
      - litellm

volumes:
  ollama_storage:
EOF

# Prepare Notebooks directory
mkdir -p notebooks
chmod 777 notebooks

# Generate a sample DSPy Jupyter Notebook
cat > notebooks/dspy_quickstart.ipynb << 'EOF'
{
 "cells": [
  {
   "cell_type": "markdown",
   "metadata": {},
   "source": [
    "# DSPy Quickstart: Unified AI Gateway\n",
    "This notebook is pre-configured to hit your LiteLLM gateway. Because we enabled Redis caching in LiteLLM, running identical prompts multiple times will be nearly instantaneous!"
   ]
  },
  {
   "cell_type": "code",
   "execution_count": null,
   "metadata": {},
   "outputs": [],
   "source": [
    "import dspy\n",
    "import os\n",
    "\n",
    "# 1. Configure DSPy to use the AI Gateway\n",
    "# Because Jupyter is on the same Docker network, we use 'http://litellm:4000/v1'\n",
    "gateway_url = 'http://litellm:4000/v1'\n",
    "api_key = os.environ.get('LITELLM_API_KEY')\n",
    "\n",
    "# We route this to our local Gemma 4 model. \n",
    "# Note: If Gemma 4 crashes, LiteLLM is configured to automatically fallback to Gemini Pro!\n",
    "lm = dspy.LM(model='openai/gemma4', api_base=gateway_url, api_key=api_key)\n",
    "dspy.settings.configure(lm=lm)"
   ]
  },
  {
   "cell_type": "code",
   "execution_count": null,
   "metadata": {},
   "outputs": [],
   "source": [
    "# 2. Define a simple DSPy Signature\n",
    "class BasicQA(dspy.Signature):\n",
    "    \"\"\"Answer questions with short factoid answers.\"\"\"\n",
    "    question = dspy.InputField()\n",
    "    answer = dspy.OutputField(desc=\"often between 1 and 5 words\")\n",
    "\n",
    "# 3. Run the Predictor\n",
    "qa = dspy.Predict(BasicQA)\n",
    "response = qa(question=\"Explain the theory of relativity in one sentence.\")\n",
    "\n",
    "print(f\"Question: Explain the theory of relativity in one sentence.\\nAnswer: {response.answer}\")"
   ]
  }
 ],
 "metadata": {
  "language_info": {
   "name": "python"
  }
 },
 "nbformat": 4,
 "nbformat_minor": 2
}
EOF

chmod 666 notebooks/dspy_quickstart.ipynb

# ==========================================
# 4. Deployment & Model Pulling
# ==========================================
echo -e "\n${YELLOW}Tearing down old containers (if any) to ensure clean state...${NC}"
docker compose down || true

echo -e "\n${YELLOW}Building Jupyter and Deploying Docker Containers...${NC}"
docker compose up -d --build

echo -e "${YELLOW}Waiting for Ollama service to initialize...${NC}"
sleep 5
while ! curl -s http://localhost:11434/api/tags >/dev/null; do
    sleep 2
done

echo -e "\n${YELLOW}Pulling Models into Ollama...${NC}"
for model in "${OLLAMA_MODELS[@]}"; do
    echo -e "Pulling ${model}..."
    docker exec ollama_server ollama pull "$model"
done

echo -e "\n${YELLOW}Verifying pulled models...${NC}"
for model in "${OLLAMA_MODELS[@]}"; do
    # FIX v3.2: Robust check using pure grep, handling tags or missing tags gracefully.
    if docker exec ollama_server ollama list | grep -qE "^${model}(:latest)?\s"; then
        echo -e "${GREEN}[OK] ${model} verified in Ollama.${NC}"
    else
        echo -e "${RED}[ERROR] ${model} failed to pull or is missing. Please check your network connection.${NC}"
        exit 1
    fi
done

# ==========================================
# 5. Output Access Instructions
# ==========================================
echo -e "\n${GREEN}==========================================${NC}"
echo -e "${GREEN}Deployment Complete v3.2!${NC}"
echo -e "${GREEN}==========================================${NC}\n"

echo -e "${YELLOW}Jupyter Notebooks (with DSPy pre-installed):${NC}"
echo -e "URL:   http://localhost:8888"
echo -e "Token: ${LITELLM_MASTER_KEY}\n"

echo -e "${YELLOW}LiteLLM AI Gateway:${NC}"
echo -e "URL:   http://localhost:4000/v1"
echo -e "Key:   ${LITELLM_MASTER_KEY}\n"

echo -e "A sample notebook '${GREEN}dspy_quickstart.ipynb${NC}' has been generated in the './notebooks' folder."
echo -e "Just open the Jupyter URL in your browser, paste the token, and open the notebook to test the models!"