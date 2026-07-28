# Framework Desktop Lab Server

Ubuntu 26.04 LTS lab host for remote development and GPU/NPU-accelerated AI inference.

Developed ad hoc (Kiro + OpenCode); lightly tested; not a security-hardened product.
AMD packages on Ubuntu lag AMD’s cutting edge. Public for what it’s worth—PRs welcome
if small and easy to verify.

## Hardware

Framework Desktop — AMD Ryzen AI Max+ 395 (Strix Halo): 16c/32t, Radeon 8060S (gfx1151),
XDNA2 NPU, 128GB unified LPDDR5x. Detail: [docs/hardware.md](docs/hardware.md).

## Purpose

- Remote dev (VS Code SSH, JetBrains Gateway, OpenCode TUI)
- Passwordless SSH; Docker/Podman; remote Docker API (TLS)
- GPU inference (ROCm + Vulkan via llama-swap); NPU via FastFlowLM
- Open WebUI; LAN OpenAI-compatible APIs (LiteLLM, llama-swap, Lemonade)

## Layout

```
setup/
├── GETTING-STARTED.md     # Install waterfall
├── AGENTS.md              # AI agent conventions + routing
├── SECURITY.md            # Threat model / secrets
├── bootstrap/             # Phase 1 scripts
├── ansible/               # Phase 2 automation (roles, playbooks)
├── docs/                  # Architecture, decisions, technical reference
├── guides/                # Client and operator how-tos
└── verify-system.sh
```

## Quick start

1. Ubuntu 26.04 Server + network + SSH keys
2. Copy `bootstrap/config.example.sh` → `config.sh` and
   `ansible/inventory/group_vars/all/local.example.yml` → `local.yml`; set
   `CHANGE_ME` values (`litellm_master_key`, `firewall_lan_subnet`, …)
3. Run `bootstrap/` scripts, then `cd ansible && ansible-playbook playbooks/site.yml`
4. Reboot; `sudo ./verify-system.sh`

But really, do step 1 then work on the framework instead of your workstation.  Clone this repo on the Framework and work on that machine locally or via SSH.  Full steps: **[GETTING-STARTED.md](GETTING-STARTED.md)**. ~45 minutes + model downloads.

## Technical defaults

- Docker (primary GPU) + optional Podman · ROCm from Ubuntu · FastFlowLM on NPU
- LiteLLM → llama-swap (local) + optional OpenRouter · Open WebUI · Ansible SSOT
- LAN access via UFW + `firewall_lan_subnet` — see [SECURITY.md](SECURITY.md)

Design rationale: [docs/decisions.md](docs/decisions.md).

## Service map

| Service | Port | Use |
|---------|------|-----|
| LiteLLM | 4000 | Recommended API (`Bearer` master key) |
| llama-swap | 8080 | Direct local models / orchestrator |
| Open WebUI | 3000 | Browser chat |
| Lemonade | 13305 | Image generation |
| Docker API | 2376 | Remote Docker (mTLS) |

Topology: [docs/architecture.md](docs/architecture.md).

```bash
export LITELLM_KEY=…   # from local.yml litellm_master_key
curl -H "Authorization: Bearer $LITELLM_KEY" http://framework:4000/v1/models
# GPU wrapper: gpu-docker rocm/pytorch:latest
sudo ./verify-system.sh
```

## Documentation

| I want to… | Start here |
|------------|------------|
| Install the server | [GETTING-STARTED.md](GETTING-STARTED.md) |
| Point a client at LiteLLM | [guides/clients.md](guides/clients.md) |
| Manage inference services | [guides/inference-ops.md](guides/inference-ops.md) |
| OpenRouter keys | [guides/openrouter.md](guides/openrouter.md) |
| OpenCode TUI | [guides/opencode-setup.md](guides/opencode-setup.md) |
| Remote Docker | [guides/docker-remote.md](guides/docker-remote.md) |
| Publish container ports | [guides/network-services.md](guides/network-services.md) |
| Technical reference map | [docs/README.md](docs/README.md) |

## License / maintainer

MIT — [LICENSE](LICENSE). Kirk Stork, 2026.
