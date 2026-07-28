# OpenCode on the Lab Server

Use OpenCode as an AI coding agent via SSH, powered by the server's local
inference stack.

The main reason for this is to use OpenCode to manage the inference server.
For example, you can ask it about errors your LAN based clients experienced and it will look at logs and the setup and be useful for figuring things out.

## Quick Start

```bash
ssh framework
cd ~/setup # or any other project you care to work with.
opencode
```

That's it. OpenCode is pre-configured to use the local LiteLLM gateway with
the master key — no external accounts, no internet required for local models.

## How It Works

```
┌─────────────────────────────────────────────────────┐
│  Lab Server (framework)                             │
│                                                     │
│  opencode TUI ──→ LiteLLM :4000 ──→ llama-swap     │
│       │                    │          :8080         │
│       │                    │           ↓            │
│       │                    │     llama-server (GPU) │
│       │                    │                        │
│       │                    └──→ OpenRouter (remote) │
│       ↓                                             │
│  project files (edit, run, test)                    │
└─────────────────────────────────────────────────────┘
```

OpenCode runs entirely on the lab server:
- The TUI renders over your SSH session
- Code edits, shell commands, and file reads happen locally on the server
- LLM inference uses the GPU-accelerated local models (zero latency to API)
- Optionally routes to OpenRouter for frontier models

## Available Models

Use `/models` inside OpenCode to switch. All models from LiteLLM are available:

### Local (free, private, fast)

Speeds are rough estimates measured once on the maintainer's system — not
guaranteed minimums. Run `./bench-inference.py` from the repo root for
current numbers on your hardware.

| Model | Use Case | Speed |
|-------|----------|-------|
| `qwen3-coder-next` | **Default** — coding agents, 262K context | ~40 tok/s |
| `qwen3.5:35b` | General reasoning, tool calling | ~42 tok/s |
| `qwen3.6:27b` | Dense model, strong reasoning | ~25 tok/s |
| `devstral-small-2` | Fast coding edits | ~25 tok/s |
| `nemotron-3-nano:4b` | Instant helpers (title gen, small tasks) | ~80 tok/s |

### Remote via OpenRouter (requires API key)

| Model | Use Case |
|-------|----------|
| `glm-5.2` | 744B frontier reasoning |
| `claude-sonnet-4` | Excellent coding + instruction following |
| `gpt-4.1` | Strong general purpose |
| `deepseek-v3` | Cost-effective reasoning |

## Default Configuration

The system-wide config lives at `/etc/opencode/opencode.json`. It sets:

- **Primary model:** `qwen3-coder-next` (262K context, ideal for large codebases)
- **Small model:** `nemotron-3-nano:4b` (used for titles, summaries)
- **Provider:** Local LiteLLM at `http://127.0.0.1:4000/v1` (with master key auth)
- **Enabled providers:** Only local by default

You don't need to configure anything to use local models.

## Per-Project Configuration

Override the system config by adding `opencode.json` in your project root:

```json
{
  "$schema": "https://opencode.ai/config.json",
  "model": "litellm/qwen3.6:27b"
}
```

Or switch models interactively with `/models` during a session.

## Adding OpenRouter (Remote Models)

To access frontier models from OpenCode, add OpenRouter to your personal config:

```bash
mkdir -p ~/.config/opencode
cat > ~/.config/opencode/opencode.json << 'EOF'
{
  "$schema": "https://opencode.ai/config.json",
  "enabled_providers": ["litellm", "openrouter"]
}
EOF
```

Then connect OpenRouter inside OpenCode:
```
/connect
```
Select **OpenRouter**, paste your API key from [openrouter.ai/keys](https://openrouter.ai/keys).

Alternatively, since LiteLLM already routes to OpenRouter (if the server-wide
key is configured), you can use frontier models directly through the `litellm`
provider without additional setup — they appear as `litellm/glm-5.2`,
`litellm/claude-sonnet-4`, etc.

## Common Workflows

### Start coding on a project
```bash
cd ~/projects/my-app
opencode
```

### Initialize OpenCode for a new project
Inside the TUI:
```
/init
```
This creates an `AGENTS.md` that helps OpenCode understand your project.

### Switch between plan and build modes
Press **Tab** to toggle. Plan mode suggests without modifying files.

### Undo changes
```
/undo
```

### Use a specific model for one session
```bash
OPENCODE_CONFIG_CONTENT='{"model":"litellm/qwen3.6:27b"}' opencode
```

### Non-interactive single-shot
```bash
opencode run "Explain the architecture of this project"
opencode run "Add input validation to the signup handler"
```

## Terminal Recommendations

For the best experience over SSH:

- **Terminal:** Use a modern terminal (WezTerm, Ghostty, Kitty, Alacritty)
- **Font:** Use a Nerd Font for icons
- **tmux/screen:** Recommended for persistent sessions — if your SSH drops,
  the OpenCode session keeps running:
  ```bash
  ssh framework
  tmux new -s code     # or tmux attach -t code
  cd ~/my-project
  opencode
  ```

## Troubleshooting

**OpenCode can't reach models:**
```bash
# Check LiteLLM is running
curl -s http://localhost:4000/health/liveliness

# Check models are available (requires master key)
curl -s -H "Authorization: Bearer $LITELLM_KEY" http://localhost:4000/v1/models | jq '.data[].id'
```

**Slow responses:**
- First request to a model may take 10–30s (llama-swap loading the model)
- Subsequent requests are fast
- Check which model is loaded: `curl -s http://localhost:8080/running`

**OpenCode not found:**
```bash
# Check installation
which opencode

# Reinstall
curl -fsSL https://opencode.ai/install | sudo bash
```

**Want to see the system config:**
```bash
cat /etc/opencode/opencode.json
```

**Override system config for testing:**
```bash
OPENCODE_CONFIG_CONTENT='{"model":"litellm/nemotron-3-nano:4b"}' opencode
```

## Reference

- [OpenCode Docs](https://opencode.ai/docs)
- [OpenCode Providers](https://opencode.ai/docs/providers/)
- [OpenCode Config](https://opencode.ai/docs/config/)
- [Lab Server Inference Guide](../docs/inference.md)
- [OpenRouter Setup](openrouter.md)
