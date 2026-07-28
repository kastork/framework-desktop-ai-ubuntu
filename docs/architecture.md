# Architecture

Lab server topology and ports. Single source of truth for the service map.

## Request flow

```
Browser → Open WebUI :3000  ──┐
                               ├──→ llama-swap :8080 → llama-server instances
IDE/scripts → LiteLLM :4000 ──┘         (ROCm / Vulkan per model)

Also: Lemonade :13305 (images)   FastFlowLM :13306 (NPU, manual flm serve)
      Docker API :2376 (TLS)     SSH :22
```

## Ports

| Port | Service | Accelerator | Default auth | Role |
|------|---------|-------------|--------------|------|
| 22 | SSH | — | Key-only | Remote shell / IDE backend |
| 2376 | Docker API | — | mTLS client cert | Remote container control |
| 3000 | Open WebUI | — | None (`WEBUI_AUTH=false`) | Browser chat |
| 4000 | LiteLLM | Routes to llama-swap (+ OpenRouter) | Bearer master key | Recommended programmatic API |
| 8080 | llama-swap | GPU (ROCm + Vulkan) | None | Model orchestrator + direct API |
| 13305 | Lemonade (`lemond`) | Auto | None | Image generation |
| 13306 | FastFlowLM | NPU (XDNA2) | None | CLI; start manually |

All inference listeners bind `0.0.0.0` and are limited by UFW to `firewall_lan_subnet`
(e.g. `192.168.0.0/24`). Docker bridge `172.17.0.0/16` may reach llama-swap :8080.

## Roles per concern

| Concern | Ansible roles | Config paths |
|---------|---------------|--------------|
| GPU text models | `llama_swap`, `rocm` | `/etc/llama-swap/config.yaml`, `/opt/llama-server/bin/` |
| API gateway | `litellm` | `/etc/litellm/config.yaml` |
| Browser UI | `llama_swap` | `/var/lib/open-webui/` |
| Images | `llama_swap` | Lemonade apt service `lemond` |
| NPU tooling | `npu` | FastFlowLM CLI |
| Containers | `docker`, `podman`, `docker_tls`, `firewall` | daemon.json, `/etc/docker/certs/` |

## Related

- Design *why*: [decisions.md](decisions.md)
- Inference config reference: [inference.md](inference.md)
- Threat model: [SECURITY.md](../SECURITY.md)
- Client usage: [guides/clients.md](../guides/clients.md)
- Service control: [guides/inference-ops.md](../guides/inference-ops.md)
