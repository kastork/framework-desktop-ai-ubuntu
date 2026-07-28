# OpenRouter API Key Setup

Connect the lab server's LiteLLM gateway to [OpenRouter](https://openrouter.ai/)
for access to frontier models (GLM-5.2, Claude Sonnet 4, GPT-4.1, etc.) alongside
your local models.

> **Cost model:** Pay-per-token, no subscription. You load credit and pay only
> for tokens consumed. Typical casual use is single-digit dollars per month.

## Prerequisites

- Lab server setup completed (Ansible playbook has run)
- SSH access to the lab server

## Setup Steps

### 1. Create an OpenRouter Account

1. Go to [https://openrouter.ai/](https://openrouter.ai/)
2. Sign up (GitHub, Google, or email)
3. Add credit at [https://openrouter.ai/credits](https://openrouter.ai/credits) — $5 is plenty to start

### 2. Generate an API Key

1. Go to [https://openrouter.ai/keys](https://openrouter.ai/keys)
2. Click **Create Key**
3. Name it something recognizable (e.g., `framework-lab`)
4. Copy the key — it starts with `sk-or-v1-`

### 3. Configure the Server

SSH into the lab server and create the API key file:

```bash
sudo tee /etc/litellm/openrouter_api_key > /dev/null << 'EOF'
OPENROUTER_API_KEY=sk-or-v1-your-key-here
EOF
sudo chmod 600 /etc/litellm/openrouter_api_key
```

Replace `sk-or-v1-your-key-here` with your actual key.

### 4. Restart LiteLLM

```bash
sudo systemctl restart litellm
```

### 5. Verify

```bash
# Set your LiteLLM master key (from local.yml)
export LITELLM_KEY="your-master-key-here"

# Check LiteLLM is healthy
curl -s http://localhost:4000/health/liveliness

# List models — should include both local and OpenRouter models
curl -s -H "Authorization: Bearer $LITELLM_KEY" http://localhost:4000/v1/models | jq '.data[].id'

# Test a remote model
curl -s -H "Authorization: Bearer $LITELLM_KEY" http://localhost:4000/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{
    "model": "deepseek-v3",
    "messages": [{"role": "user", "content": "Say hello in one word."}]
  }' | jq '.choices[0].message.content'
```

## Available Models

After setup, these models are available at `http://framework:4000/v1`:

| Model Name | What It Is | Approximate Cost |
|------------|-----------|------------------|
| `glm-5.2` | Z.ai 744B MoE — frontier reasoning + coding | $0.56/$1.76 per M tokens |
| `claude-sonnet-4` | Anthropic — excellent coding + instruction following | $3/$15 per M tokens |
| `gpt-4.1` | OpenAI — strong general purpose | $2/$8 per M tokens |
| `deepseek-v3` | DeepSeek — cost-effective reasoning | $0.30/$0.88 per M tokens |

Use them exactly like local models — same endpoint, same format, with your
LiteLLM master key:

```bash
curl -H "Authorization: Bearer $LITELLM_KEY" http://framework:4000/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{"model": "glm-5.2", "messages": [{"role": "user", "content": "Explain monads."}]}'
```

## Usage from Clients

All clients pointed at `http://framework:4000/v1` must send
`Authorization: Bearer <key>` (your `litellm_master_key`). Any tool that
supports OpenAI-compatible endpoints supports this:

- **VS Code / Continue:** Set `apiKey` in provider config
- **JetBrains / Junie:** In Settings → Tools → AI Assistant → Model Settings,
  set Endpoint URL to `http://framework:4000/v1` and paste your master key
- **Python (OpenAI library):** `OpenAI(base_url="http://framework:4000/v1", api_key="your-key")`
- **Open WebUI:** Models appear in the dropdown (if WebUI is configured to use LiteLLM)
- **Scripts/agents:** Add `-H "Authorization: Bearer $LITELLM_KEY"` to curl calls

**Environment variable tip:** Add `export LITELLM_KEY=your-key` to your shell
profile (`~/.bashrc`, `~/.zshrc`) on client machines so you don't have to
retype it for every curl command.

## Managing Your Key

**Rotate the key:**
```bash
# Generate a new key at https://openrouter.ai/keys, then:
sudo sed -i 's/OPENROUTER_API_KEY=.*/OPENROUTER_API_KEY=sk-or-v1-new-key/' /etc/litellm/openrouter_api_key
sudo systemctl restart litellm
```

**Disable OpenRouter (keep local models only):**
```bash
sudo rm /etc/litellm/openrouter_api_key
sudo systemctl restart litellm
```
LiteLLM will still start — OpenRouter models will appear in the list but return
errors if called. Local models are unaffected.

**Monitor spend:**
- Dashboard: [https://openrouter.ai/activity](https://openrouter.ai/activity)
- Set budget alerts at [https://openrouter.ai/settings/limits](https://openrouter.ai/settings/limits)

## Adding More Models

To expose additional OpenRouter models, edit the Ansible defaults:

```yaml
# ansible/roles/litellm/defaults/main.yml
openrouter_models:
  - name: "glm-5.2"
    model: "openrouter/zai/glm-5.2"
  - name: "claude-sonnet-4"
    model: "openrouter/anthropic/claude-sonnet-4"
  # Add more:
  - name: "gemini-2.5-pro"
    model: "openrouter/google/gemini-2.5-pro-preview"
```

Then re-run the playbook: `ansible-playbook playbooks/site.yml --tags litellm`

Browse available models at [https://openrouter.ai/models](https://openrouter.ai/models).
The `model` field uses the format `openrouter/<provider>/<model-slug>` — find the
slug on each model's page.

## Troubleshooting

**Models listed but requests fail with auth error:**
- Check the key file exists: `sudo cat /etc/litellm/openrouter_api_key`
- Verify the key is valid: `curl -H "Authorization: Bearer sk-or-v1-..." https://openrouter.ai/api/v1/models`
- Restart after changes: `sudo systemctl restart litellm`

**OpenRouter models not appearing in model list:**
- Confirm the Ansible playbook deployed the config: `grep openrouter /etc/litellm/config.yaml`
- Re-run the playbook if needed

**Timeouts on long responses:**
- Remote models have a 600-second timeout configured
- For very long reasoning chains, this may need increasing in the LiteLLM config

**Local models still work without OpenRouter:**
- Yes — if the key file is missing or invalid, local models are completely unaffected

## Related

- [Connecting clients](clients.md) — point IDEs/scripts at LiteLLM
- [Inference ops](inference-ops.md) — restart/logs for `litellm`
