# Changelog

Breaking and migration notes. Durable *why*: [decisions.md](decisions.md).

## July 2026 — LiteLLM Master Key Authentication

**Breaking change:** LiteLLM now requires Bearer token authentication on all API
requests (port 4000). This protects OpenRouter credits from unauthorized LAN access.

**Migration for existing deployments:**

1. Generate a master key:
   ```bash
   openssl rand -hex 32
   ```

2. Add it to `ansible/inventory/group_vars/all/local.yml`:
   ```yaml
   litellm_master_key: "your-generated-key-here"
   ```

3. Re-run the playbook:
   ```bash
   cd ~/setup/ansible
   ansible-playbook playbooks/site.yml --tags litellm
   ```

4. Update all LAN clients to send `Authorization: Bearer <key>` with LiteLLM requests.

**Key rotation:** If the key leaks or needs changing, generate a new one, update
`local.yml`, re-run the playbook, and redistribute to trusted LAN users. Old keys
are immediately invalidated.

See [SECURITY.md](../SECURITY.md) for the full security model.

## June 2026 — Ubuntu 26.04 Migration

This project was originally built for Ubuntu 25.10 with manual GPU driver
installation (DKMS), custom ROCm container testing scripts, and LM Studio
as the inference runtime.

When Ubuntu 26.04 LTS shipped with ROCm in the official repositories and
the XDNA2 NPU driver built into kernel 7.0, the project was significantly
simplified:

- **Removed:** Manual GPU driver bootstrap script, ROCm container test scripts,
  LM Studio AppImage management, radeontop from-source build
- **Added:** `apt install rocm` via ansible, NPU inference with FastFlowLM,
  Lemonade for multi-accelerator routing, LAN-accessible inference APIs,
  nvtop/amdgpu_top monitoring
- **Result:** ~500 fewer lines of code, three inference paths (GPU, NPU,
  multi-accelerator), all installable from packages

The system went from "manually configured GPU compute lab" to
"inference server with GPU + NPU accessible to the whole LAN."

## June 2026 — Ollama → llama-swap + Open WebUI

The initial 26.04 stack used Ollama for GPU inference, but Ollama's bundled
ROCm libraries failed to detect the gfx1151 iGPU reliably. Ollama was
replaced by a llama-swap + llama-server stack, and Open WebUI was added as
a browser chat interface. See [decisions.md](decisions.md).

- **Removed:** Ollama (`inference` Ansible role, port 11434, the ollama-log-proxy)
- **Added:** llama-swap (port 8080) orchestrating ROCm + Vulkan llama-server
  binaries, Open WebUI (port 3000), hybrid ROCm/Vulkan backend assignment,
  the `opencode` Ansible role (AI coding agent TUI)
- **Kept:** LiteLLM gateway (port 4000), reconfigured to route to llama-swap
  instead of Ollama; Lemonade (port 13305) for image generation

The result is a faster, more controllable inference stack with a proper
browser UI, all still reachable over the LAN.
