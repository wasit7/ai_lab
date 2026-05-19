# AI Lab Workspace: Core Essentials Environment

Welcome to the AI Lab Workspace! This repository contains the automated setup scripts and configuration files required to bootstrap a complete LLM-based project environment on an Ubuntu machine equipped with an NVIDIA GPU.

---

## Objective

To establish a robust, unified, and locally-hosted AI gateway environment. This setup integrates local models (via Ollama), cloud models (via Gemini), a unified API interface (via LiteLLM), caching (via Redis), and an interactive development environment (via Jupyter and DSPy).

---

## System Architecture

The deployment script spins up the following services using Docker Compose:

- **Ollama (`ollama_server`):** Hosts and runs local, open-source language models (e.g., `gemma4`, `gpt-oss`). Configured to utilize available NVIDIA GPUs.
- **LiteLLM (`litellm_proxy`):** Acts as the AI Gateway. Provides an OpenAI-compatible API endpoint that routes requests to either local Ollama models or the Gemini API. Handles automatic fallback (e.g., routing to Gemini if a local model fails).
- **Redis (`redis_cache`):** Provides caching for LiteLLM, significantly speeding up responses for identical prompts.
- **Jupyter Notebook (`jupyter_dspy`):** A custom Jupyter environment pre-installed with `dspy-ai` and `openai` libraries, ready for prompt engineering and model interaction.

---

## Prerequisites

Before running the deployment script, ensure your host Ubuntu machine meets the following requirements:

- **Ubuntu OS:** Installed from BIOS.
- **NVIDIA Drivers:** Ensure your NVIDIA drivers are installed and functioning.
  Verify by running:
  ```bash
  nvidia-smi
  ```
- **CUDA Toolkit:** Version 13.2 is recommended.
- **Essential Tools:** Install required build tools:
  ```bash
  sudo apt update
  sudo apt install build-essential curl wget
  ```
- **Docker & Docker Compose:** Must be installed.
- **NVIDIA Container Toolkit:** Must be installed and configured in Docker to allow containers access to the GPU.

---

## Installation & Deployment

This project uses an automated bash script (`setup.sh`) to generate necessary configuration files, generate secure keys, and deploy the Docker containers.

### 1. Clone or Prepare the Repository

Ensure you have the script locally. If you copied it via cURL/gist, ensure it's saved as `setup.sh` and made executable:

```bash
chmod +x setup.sh
```

### 2. Run the Setup Script

Execute the deployment script. The script will check for prerequisites, prompt for an API key if not found, generate configuration files, and build the Docker containers:

```bash
./setup.sh
```

**What the script does:**

1. Verifies dependencies (`curl`, `docker`, `docker compose`, `nvidia-smi`, NVIDIA Container Toolkit).
2. Prompts for your `GEMINI_API_KEY` (if not already set in the environment).
3. Auto-generates a secure master key for LiteLLM and Jupyter, saving it to a `.env` file.
4. Generates `litellm_config.yaml` with model routing and fallback logic.
5. Generates `Dockerfile.jupyter` and `docker-compose.yml`.
6. Generates a sample Jupyter notebook (`notebooks/dspy_quickstart.ipynb`).
7. Tears down any existing containers from this project and deploys the new stack (`docker compose up -d --build`).
8. Pulls the specified models (`gemma4`, `gpt-oss`) into the Ollama container.

---

## Usage

Once the script completes successfully, it will output the necessary URLs and tokens.

### Accessing Jupyter Notebooks

| Field | Value |
|---|---|
| **URL** | `http://localhost:8888` |
| **Token** | Use the `LITELLM_MASTER_KEY` generated in your `.env` file (printed to the console) |

Open the `notebooks` folder and run `dspy_quickstart.ipynb` to test the connection to your LiteLLM gateway using DSPy.

### Accessing the LiteLLM API Gateway

| Field | Value |
|---|---|
| **Base URL** | `http://localhost:4000/v1` |
| **API Key** | Use the `LITELLM_MASTER_KEY` |

You can point any OpenAI-compatible client library to this base URL to interact with your configured models.

---

## Configuration Details (`litellm_config.yaml`)

The default configuration sets up three models:

| Model | Type | Provider |
|---|---|---|
| `gemma4` | Local | Ollama |
| `gpt-oss` | Local | Ollama |
| `gemini-pro` | Cloud | Gemini API |

**Fallbacks:** If `gemma4` or `gpt-oss` fail to respond, the gateway is configured to automatically fall back and route the request to `gemini-pro`.

---

## Troubleshooting

**Models failing to pull**
Ensure your host machine has a stable internet connection. You can manually pull models by running:
```bash
docker exec -it ollama_server ollama pull <model_name>
```

**GPU not detected in Ollama**
Double-check that the NVIDIA Container Toolkit is installed and that Docker is configured to use the `nvidia` runtime. Restart the Docker daemon if necessary.

**Command not found errors**
Ensure all prerequisites (like `curl`, `docker`) are correctly installed and in your system's `PATH`.

---

## License

[Specify License Here, e.g., MIT]