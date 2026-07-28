# Inference Reference

Server-side configuration for the AI inference stack. Topology:
[architecture.md](architecture.md). Design rationale: [decisions.md](decisions.md).
Operator ctl: [guides/inference-ops.md](../guides/inference-ops.md). Clients:
[guides/clients.md](../guides/clients.md).

## How the pieces fit

**llama-swap** manages llama-server processes (one per active model), starts them
on demand, and unloads them after idle TTL. Models use ROCm (long context / large)
or Vulkan/RADV (short context / fast)—see decisions for backend assignment.

**LiteLLM** is the OpenAI-compatible gateway for IDEs, agents, and scripts. It routes
to llama-swap and optional OpenRouter models. Requires
`Authorization: Bearer <litellm_master_key>` (`local.yml`).

**Open WebUI** is browser chat against llama-swap. Data in `/var/lib/open-webui/`.

**Lemonade** (`lemond`, :13305) — image generation (SDXL).

**FastFlowLM** — NPU CLI; manual `flm serve` on :13306 when needed.

## Server config paths

| Path | Purpose |
|------|---------|
| `/etc/llama-swap/config.yaml` | Models, backends, flags, TTL, memory matrix |
| `/opt/llama-server/bin/llama-server-{rocm,vulkan}` | Inference binaries |
| `/home/models/` | GGUF files |
| `/etc/litellm/config.yaml` | Gateway routes + master key (mode 0600) |
| `/var/log/litellm/` | Request logs (NDJSON) |
| `/var/lib/open-webui/` | Chat UI persistence |

## Default models

Downloaded by the `llama_swap` role:

| Model | Backend | Size | Use case |
|-------|---------|------|----------|
| `qwen3.5:35b` | ROCm | ~21 GB | General assistant, reasoning, tools |
| `qwen3.6:27b` | ROCm | ~17 GB | Dense, vision, thinking |
| `qwen3-coder-next` | ROCm | ~49 GB | Coding agents (80B MoE, 262K) |
| `qwen3.5:9b` | Vulkan | ~6 GB | Fast general fallback |
| `devstral-small-2` | Vulkan | ~14 GB | Fast coding edits |
| `nemotron-3-nano:4b` | Vulkan | ~5 GB | Instant helpers |

**Image (Lemonade):** `SDXL-Turbo` (fast), `SDXL-Base-1.0` (quality).

## Model management

llama-swap loads models on first request and unloads after TTL. Large models use
longer TTLs. The memory matrix blocks incompatible simultaneous loads. GGUFs in
`/home/models/` are served directly—no separate pull API.

To add a model:

1. Download GGUF to `/home/models/` (e.g. `hf` CLI)
2. Add entry in `/etc/llama-swap/config.yaml`
3. Add LiteLLM entry in `/etc/litellm/config.yaml` if it should appear on :4000
4. `sudo systemctl restart llama-swap litellm`

Macros (flags applied to every model) and backend env vars are defined in the
llama-swap config; meanings live in [decisions.md](decisions.md).

## OpenRouter

Optional frontier models via LiteLLM. Key setup:
[guides/openrouter.md](../guides/openrouter.md). Default remote aliases include
`glm-5.2`, `claude-sonnet-4`, `gpt-4.1`, `deepseek-v3` (600s timeout). Without an
API key, names may still list but requests fail.

## Performance reference

Rough order-of-magnitude on the maintainer’s host—not guarantees. Throughput varies
with prompt size, context fill, `--parallel`, KV type, and warm state. Measure with
`./bench-inference.py`.

| Model | Backend | ~tok/s |
|-------|---------|--------|
| Qwen3.5 35B (MoE) | ROCm | ~42 |
| Qwen3.6 27B | ROCm | ~25 |
| Qwen3-Coder-Next | ROCm | ~40 |
| Qwen3.5 9B | Vulkan | ~30 |
| Devstral Small 2 | Vulkan | ~25 |
| Nemotron-3-Nano 4B | Vulkan | ~80 |
| Llama 3.2 1B | NPU/FLM | ~15–20 |

## Smoke checks

```bash
curl -s http://localhost:8080/v1/models | jq '.data[].id'
curl -s -H "Authorization: Bearer $LITELLM_KEY" http://localhost:4000/v1/models | jq '.data[].id'
curl -s -o /dev/null -w "%{http_code}" http://localhost:3000
curl -s http://localhost:13305/v1/models | jq .
```

Full service lifecycle and verification sequences: [guides/inference-ops.md](../guides/inference-ops.md).
Issues: [troubleshooting.md](troubleshooting.md).
