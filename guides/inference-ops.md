# Inference Operations

How to start, stop, and monitor the inference services on the Framework lab server.
Topology: [docs/architecture.md](../docs/architecture.md). Config reference:
[docs/inference.md](../docs/inference.md).

## Service Summary

| Service | systemd unit | Port | Role | Ansible-managed |
|---------|-------------|------|------|-----------------|
| llama-swap | `llama-swap` | 8080 | Model orchestrator + OpenAI API | Yes |
| Open WebUI | `open-webui` | 3000 | Browser chat interface | Yes |
| LiteLLM | `litellm` | 4000 | Programmatic API gateway | Yes |
| Lemonade | `lemond` | 13305 | Image generation | Yes |

> **Note:** FastFlowLM (NPU) is installed as a CLI tool, not a service.
> See the [FastFlowLM section below](#fastflowlm-npu--optional-standalone)
> if you want to run it as a standalone service.

## Web Interfaces

- **Open WebUI** — `http://framework:3000` — Full chat interface with conversation history
- **llama-swap UI** — `http://framework:8080/ui` — Log viewer and model status
- **Lemonade** — `http://framework:13305` — Image generation web UI

## llama-swap (Model Orchestrator)

The core inference engine. Manages llama-server processes, starting them on demand
and unloading them after idle timeout. Config at `/etc/llama-swap/config.yaml`.

```bash
sudo systemctl status llama-swap
sudo systemctl start llama-swap
sudo systemctl stop llama-swap
sudo systemctl restart llama-swap

# Systemd logs
journalctl -u llama-swap -f

# Built-in log streaming (more useful — shows model output)
curl -Ns http://localhost:8080/logs/stream

# Check running models
curl -s http://localhost:8080/running | jq .

# Prometheus metrics
curl http://localhost:8080/metrics

# Verify API
curl -s http://localhost:8080/v1/models | jq .
```

### Configuration

Edit `/etc/llama-swap/config.yaml` to:
- Add/remove models
- Change context sizes
- Adjust TTL (idle timeout)
- Modify memory matrix rules

After editing, restart:

```bash
sudo systemctl restart llama-swap
```

### Model Files

GGUF files live in `/home/models/`. To add a new model:

```bash
# Download
sudo /root/.local/bin/hf download <repo> <filename> --local-dir /home/models

# Add to config
sudo nano /etc/llama-swap/config.yaml

# Restart
sudo systemctl restart llama-swap
```

## Open WebUI (Browser Chat)

Runs as a Docker container managed by systemd. Data stored at `/var/lib/open-webui/`.

```bash
sudo systemctl status open-webui
sudo systemctl start open-webui
sudo systemctl stop open-webui
sudo systemctl restart open-webui

# Container logs
docker logs -f open-webui

# Verify
curl -s -o /dev/null -w "%{http_code}" http://localhost:3000
```

No authentication is required (`WEBUI_AUTH=false`). All llama-swap models
appear automatically.

## LiteLLM (API Gateway)

Unified OpenAI-compatible proxy. Runs as a Docker container managed by systemd.
Config at `/etc/litellm/config.yaml`.

```bash
sudo systemctl status litellm
sudo systemctl start litellm
sudo systemctl stop litellm
sudo systemctl restart litellm

journalctl -u litellm -f

# Health check (no auth needed)
curl -s http://localhost:4000/health/liveliness

# Verify (requires master key)
curl -s -H "Authorization: Bearer $LITELLM_KEY" http://localhost:4000/v1/models | jq .
```

### Adding Models to LiteLLM

LiteLLM only exposes models explicitly listed in its config. After adding a model
to llama-swap, also add it to `/etc/litellm/config.yaml`:

```yaml
  - model_name: my-new-model
    litellm_params:
      model: openai/my-new-model
      api_base: http://127.0.0.1:8080/v1
      api_key: "not-needed"
```

Then restart: `sudo systemctl restart litellm`

### Request Logging

LiteLLM logs all requests as NDJSON to `/var/log/litellm/`. Useful for debugging
client behavior and tracking usage.

## Lemonade (Image Generation)

Installed from the `lemonade-server` apt package; service unit is `lemond`.

```bash
sudo systemctl status lemond
sudo systemctl start lemond
sudo systemctl stop lemond
sudo systemctl restart lemond

journalctl -u lemond -f

# Verify
lemonade status
curl http://localhost:13305/v1/models
```

## FastFlowLM (NPU) — Optional Standalone

The NPU is normally accessed through Lemonade, which routes to it automatically.
A standalone FastFlowLM service is only needed if you want to pin specific clients
directly to the NPU.

FastFlowLM does not ship a systemd unit. To run it as a standalone service, create one:

```bash
sudo tee /etc/systemd/system/fastflowlm.service > /dev/null << 'EOF'
[Unit]
Description=FastFlowLM NPU Inference Server
After=network.target

[Service]
Type=simple
ExecStart=/usr/bin/flm serve llama3.2:1b --host 0.0.0.0 --port 13306
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable --now fastflowlm
```

Then manage it like the others:

```bash
sudo systemctl status fastflowlm
journalctl -u fastflowlm -f
curl http://localhost:13306/v1/models
```

## Quick Health Check

```bash
# All services running?
systemctl is-active llama-swap open-webui litellm lemond

# APIs responding?
curl -s http://localhost:8080/v1/models | jq '.data | length'
curl -s -H "Authorization: Bearer $LITELLM_KEY" http://localhost:4000/v1/models | jq '.data | length'
curl -s -o /dev/null -w "%{http_code}\n" http://localhost:3000
curl -s http://localhost:13305/v1/models | jq '.data | length'
```

## Full Verification

Test actual inference end-to-end:

```bash
# Fast model via llama-swap
curl -s http://localhost:8080/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{"model":"nemotron-3-nano:4b","messages":[{"role":"user","content":"Say hello."}]}' \
  | jq '.choices[0].message.content'

# Same via LiteLLM (requires master key)
curl -s -H "Authorization: Bearer $LITELLM_KEY" http://localhost:4000/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{"model":"nemotron-3-nano:4b","messages":[{"role":"user","content":"Say hello."}]}' \
  | jq '.choices[0].message.content'

# Thinking model (verify reasoning tokens work)
curl -s http://localhost:8080/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{"model":"qwen3.5:35b","messages":[{"role":"user","content":"What is 2+2? Think step by step."}]}' \
  | jq '.choices[0].message'

# Model swap (confirm different model loads)
curl -s http://localhost:8080/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{"model":"qwen3.5:9b","messages":[{"role":"user","content":"Who are you?"}]}' \
  | jq '.choices[0].message.content'

# Check what's loaded after the above
curl -s http://localhost:8080/running
```

## Autostart on Boot

All services are enabled at boot by the Ansible playbook:
- `llama-swap.service`
- `open-webui.service`
- `litellm.service`
- `lemond.service`

If you created the optional FastFlowLM unit manually, enable it separately:

```bash
sudo systemctl enable fastflowlm
```

## Stopping Everything

To free all GPU memory (e.g., for other GPU workloads):

```bash
sudo systemctl stop llama-swap open-webui litellm
```

llama-swap will kill all child llama-server processes when stopped.
