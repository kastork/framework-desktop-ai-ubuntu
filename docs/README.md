# Technical Documentation

Server-side reference and design rationale. For day-to-day **client and operator**
steps, prefer [guides/](../guides/).

## When to read what

| Topic | Start here | Also |
|-------|------------|------|
| System map, ports, request flow | [architecture.md](architecture.md) | [SECURITY.md](../SECURITY.md) |
| Why we chose X | [decisions.md](decisions.md) | [CHANGELOG.md](CHANGELOG.md) |
| Inference config (paths, models, flags) | [inference.md](inference.md) | [guides/inference-ops.md](../guides/inference-ops.md) |
| Inference failures | [troubleshooting.md](troubleshooting.md) | guides above |
| GPU / ROCm | [rocm.md](rocm.md) | role `ansible/roles/rocm/` |
| NPU / FastFlowLM | [npu.md](npu.md) | role `ansible/roles/npu/` |
| Containers, Docker TLS, ufw-docker | [docker.md](docker.md) | [guides/docker-remote.md](../guides/docker-remote.md) |
| Remote IDE notes | [remote-access.md](remote-access.md) | [guides/clients.md](../guides/clients.md) |
| SSH keys (install-time) | [GETTING-STARTED.md](../GETTING-STARTED.md) | [ssh.md](ssh.md) |
| Hardware | [hardware.md](hardware.md) | — |

## File inventory (canonical names)

| File | Audience | Role |
|------|----------|------|
| `architecture.md` | all | Single topology + ports table |
| `decisions.md` | maintainers / agents | Stable design rationales |
| `CHANGELOG.md` | all | When/breaking changes |
| `inference.md` | operators / agents | Server-side inference reference |
| `docker.md` | operators / agents | Docker/Podman + TLS outcomes |
| `rocm.md`, `npu.md`, `hardware.md` | operators | Accelerator / host details |
| `troubleshooting.md` | operators | Inference issues |
| `remote-access.md` | operators | Lab-specific remote IDE notes |
| `ssh.md` | installers | Short SSH troubleshooting |

## Compatibility stubs

Older paths (`container-strategy.md`, `docker-api-security.md`, OS-specific Docker
guides, etc.) may remain as short redirects during transition—follow the link
on the stub to the canonical file.
