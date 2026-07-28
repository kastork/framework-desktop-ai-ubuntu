# AGENTS.md

Conventions and routing for AI coding agents in this repository.
Human install/overview: [README.md](README.md). Doc map: [docs/README.md](docs/README.md).

**Do not bulk-load** `guides/` or full `docs/` unless the task needs them—use the table below.

## Task routing

| Change area | Open first | Then if needed |
|-------------|------------|----------------|
| Overview / install path | [GETTING-STARTED.md](GETTING-STARTED.md) | [ansible/README.md](ansible/README.md) |
| Ansible roles / vars / tags | [ansible/README.md](ansible/README.md), role `defaults/` + `tasks/` | matching `docs/*.md` |
| Inference stack / models | [docs/inference.md](docs/inference.md), [docs/decisions.md](docs/decisions.md) | [guides/inference-ops.md](guides/inference-ops.md), `ansible/roles/llama_swap/`, `ansible/roles/litellm/` |
| Inference troubleshooting | [docs/troubleshooting.md](docs/troubleshooting.md) | [docs/inference.md](docs/inference.md) |
| Containers / Docker TLS / firewall | [docs/docker.md](docs/docker.md) | [guides/docker-remote.md](guides/docker-remote.md), [guides/network-services.md](guides/network-services.md) |
| ROCm / GPU | [docs/rocm.md](docs/rocm.md) | `ansible/roles/rocm/` |
| NPU | [docs/npu.md](docs/npu.md) | `ansible/roles/npu/` |
| LAN clients / auth UX | [guides/clients.md](guides/clients.md) | [SECURITY.md](SECURITY.md) |
| Secrets / threat model | [SECURITY.md](SECURITY.md), `local.example.yml` | — |
| Design rationale / policy | [docs/decisions.md](docs/decisions.md) | [docs/CHANGELOG.md](docs/CHANGELOG.md) |
| Topology / ports | [docs/architecture.md](docs/architecture.md) | — |

## Key paths

| Path | Contents |
|------|----------|
| `/home/models` | GGUF model files (dedicated NVMe volume) |
| `/etc/llama-swap/config.yaml` | llama-swap model + backend config |
| `/opt/llama-server/bin/` | llama-server binaries (rocm + vulkan) |
| `/etc/litellm/config.yaml` | LiteLLM gateway config (mode 0600, contains master key) |
| `/etc/opencode/opencode.json` | OpenCode system-wide config (owner: admin_user, 0600) |
| `/var/lib/open-webui/` | Open WebUI persistent data |
| `/dev/kfd`, `/dev/dri` | GPU devices |
| `/dev/accel/accel0` | NPU device |
| `ansible/` | Playbooks, roles, inventory (run from `ansible/` dir) |

## Conventions

- **Ansible facts:** Use `ansible_facts['x']` syntax, not the deprecated `ansible_x`.
- **Python packages:** Install via `pipx` (PEP 668 is enforced on Ubuntu 26.04; system pip is blocked).
- **PPAs:** Detect by file existence before adding — avoids duplicate GPG key issues.
- **Lemonade service name:** `lemond` (not `lemonade-server`).
- **Secrets:** Never commit secrets. `local.yml`, `bootstrap/config.sh`, and key material (`*.pem`, `*.key`, `.env`) are gitignored. Tracked files contain only `CHANGE_ME`/placeholder values; a guard in `playbooks/site.yml` fails the run if they are unchanged. The LiteLLM master key lives in gitignored `local.yml`.
- **LiteLLM auth:** All requests to LiteLLM (port 4000) require `Authorization: Bearer <master_key>`. When testing with curl, the key is in `ansible/inventory/group_vars/all/local.yml` as `litellm_master_key`.
- **Config files under `/etc/`:** Require root to write. Use `sudo` with exact string replacement (e.g. `sudo sed -i` or a `sudo python3` heredoc); the edit tool cannot write to `/etc/` directly.
- **Docs SSOT:** Ports/topology → `docs/architecture.md`; design *why* → `docs/decisions.md`; client snippets → `guides/clients.md`; service ctl → `guides/inference-ops.md`. Prefer cross-links over pasting tables.
