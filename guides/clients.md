# Connecting Clients to the Lab Server

How to point any OpenAI-compatible client on your local network at the lab
server's inference gateway. Written for **LAN users** — you don't need SSH or
admin access to the server, just the master key and network reachability.

## Prerequisites

- A machine on the same LAN as the lab server (e.g. `192.168.0.0/24`)
- The server hostname (`framework`) or its IP address
- The **LiteLLM master key** (see below)

## The Master Key

The OpenRouter connection set up by the automations in this project means any LiteLLM client on your network can spend token credits.
Therefore, by default, the automations also configure LiteLLM to demand authentication from LAN clients using a simple master key setup.

All requests to the LiteLLM gateway (port `4000`) require an API key, sent as:

```
Authorization: Bearer <your-litellm-master-key>
```

- **Get the key from whoever set up the server.** It lives in their (gitignored)
  `ansible/inventory/group_vars/all/local.yml` as `litellm_master_key`.
- Treat it as a secret. Anyone holding it can use the gateway — and if the
  server has OpenRouter configured, that means it can spend the admin's
  OpenRouter credits.
- On your client machine, store it in an environment variable so you don't
  paste it into every command:

  ```bash
  # Linux / macOS (use ~/.zshrc instead of ~/.bashrc on macOS default shell)
  echo 'export LITELLM_KEY="your-litellm-master-key"' >> ~/.bashrc
  source ~/.bashrc

  # PowerShell (Windows)
  setx LITELLM_KEY "your-litellm-master-key"
  ```

## Endpoints at a Glance

| Endpoint | URL | Auth | Use for |
|----------|-----|------|---------|
| **LiteLLM (recommended)** | `http://framework:4000/v1` | `Bearer <master-key>` | IDEs, scripts, agents — unified local + remote models |
| llama-swap (direct) | `http://framework:8080/v1` | None | Direct local-model API, bypassing LiteLLM |
| Open WebUI (browser) | `http://framework:3000` | None | Browser chat with conversation history |

Use LiteLLM unless you have a reason not to — it adds consistent model naming,
request logging, and routes to both local models and (if configured) remote
frontier models via OpenRouter.

## Available Models

Point any client at `http://framework:4000/v1` and pick a model by name.

**Local (free, private, on-device):**

| Model | Use Case |
|-------|----------|
| `qwen3-coder-next` | Coding agents, long context (262K) |
| `qwen3.5:35b` | General reasoning, tool calling |
| `qwen3.6:27b` | Dense model, vision, thinking mode |
| `qwen3.5:9b` | Fast general fallback |
| `devstral-small-2` | Fast coding edits |
| `nemotron-3-nano:4b` | Instant helpers (titles, small tasks) |

**Remote via OpenRouter (pay-per-token, optional):** `glm-5.2`,
`claude-sonnet-4`, `gpt-4.1`, `deepseek-v3`. These appear in the model list
only if the server admin has configured an OpenRouter key — see
[OpenRouter Setup](openrouter.md).

List what's currently available:
```bash
curl -H "Authorization: Bearer $LITELLM_KEY" http://framework:4000/v1/models | jq '.data[].id'
```

## Client Setup

Every section below assumes you've set `$LITELLM_KEY` as described above
(replace it with the literal key if you haven't).

### VS Code / Continue

In `.continue/config.json` (or the Continue settings UI):

```json
{
  "models": [{
    "provider": "openai",
    "title": "Qwen3 Coder (lab)",
    "model": "qwen3-coder-next",
    "apiBase": "http://framework:4000/v1",
    "apiKey": "your-litellm-master-key"
  }]
}
```

Add more entries to expose additional models in the model picker.

### JetBrains (Junie / AI Assistant)

1. **Settings → Tools → AI Assistant → Model Settings**
2. Set **Endpoint URL** to `http://framework:4000/v1`
3. Paste your master key into the API key field
4. Set the model name (e.g. `qwen3-coder-next`)

### Python (OpenAI library)

```python
from openai import OpenAI

client = OpenAI(
    base_url="http://framework:4000/v1",
    api_key="your-litellm-master-key",
)

resp = client.chat.completions.create(
    model="qwen3-coder-next",
    messages=[{"role": "user", "content": "Explain this function."}],
)
print(resp.choices[0].message.content)
```

Streaming works the same way — pass `stream=True`.

### curl / shell

```bash
# List models
curl -H "Authorization: Bearer $LITELLM_KEY" http://framework:4000/v1/models

# Chat completion
curl -H "Authorization: Bearer $LITELLM_KEY" http://framework:4000/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{"model":"qwen3.5:35b","messages":[{"role":"user","content":"Hello"}]}'
```

### Open WebUI (browser)

No key, no setup — just browse to `http://framework:3000` and start chatting.
All local models appear in the dropdown automatically. Conversation history
persists on the server.

### Any other OpenAI-compatible client

- **Base URL:** `http://framework:4000/v1`
- **API key:** your master key
- **Model:** one of the names from the table above

Any tool that accepts a custom OpenAI base URL (Aider, Cursor, LibreChat, etc.)
works the same way — point it at the URL above and supply the key.

## Troubleshooting

**`401 Unauthorized`** — the master key is missing, wrong, or not sent. Confirm
`$LITELLM_KEY` is set (`echo $LITELLM_KEY`) and that your client is actually
sending it as `Authorization: Bearer <key>`.

**`404` / model not found** — the model name is wrong or not exposed through
LiteLLM. List available models with the curl command above and copy the name
exactly (including the `:35b` suffix where present).

**Connection refused / timeout** — you're not on the same LAN, the hostname
doesn't resolve, or the server's firewall isn't permitting your subnet. Try
the server's IP instead of `framework`, and confirm with the admin that your
subnet is in `firewall_lan_subnet`.

**First request is slow** — llama-swap loads models on demand (10–30s for a
large model on first use). Subsequent requests are fast.

**Remote models return errors** — OpenRouter isn't configured on the server
(they'll still show in the model list). See [OpenRouter Setup](openrouter.md).

## Reference

- [Architecture](../docs/architecture.md) — topology and ports
- [Inference reference](../docs/inference.md) — server config
- [OpenRouter Setup](openrouter.md) — enabling remote frontier models
- [Inference ops](inference-ops.md) — server-side service control (admin)
- [LiteLLM Proxy Docs](https://docs.litellm.ai/docs/proxy/quick_start)
