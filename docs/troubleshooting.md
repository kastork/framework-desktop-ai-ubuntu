# Inference Troubleshooting

Known issues and solutions for the inference stack (llama-swap, LiteLLM, llama-server).

## 401 Unauthorized from LiteLLM

**Symptom:** Requests to `http://framework:4000/v1/...` return:
```json
{"error": {"message": "No API key passed. Please pass api_key in the request header", "type": "invalid_request_error"}}
```

**Root Cause:** LiteLLM now requires Bearer token authentication. All requests
must include `Authorization: Bearer <key>` where `<key>` is your
`litellm_master_key` from `local.yml`.

**Solution:**

For curl:
```bash
curl -H "Authorization: Bearer $LITELLM_KEY" http://framework:4000/v1/models
```

For Python (OpenAI library):
```python
client = OpenAI(base_url="http://framework:4000/v1", api_key="your-key")
```

For IDEs (VS Code, JetBrains): Add the API key in the provider settings.

**Environment variable:** Set `export LITELLM_KEY=your-key` in your shell
profile to avoid retyping it.

**If you forgot the key:** Check `ansible/inventory/group_vars/all/local.yml` on
the server, or regenerate it (see SECURITY.md "Key Rotation").

## Context Window Exceeded with Large-Context Models

**Symptom:** AI coding agents (Junie, Kiro, etc.) fail silently mid-task.
The agent reports the task stopped but does not show the underlying error.
LiteLLM logs show:

```
ContextWindowExceededError: OpenAIException - request (82301 tokens)
exceeds the available context size (65536 tokens), try increasing it
```

**Root Cause:** llama-server divides `--ctx-size` evenly across `--parallel`
slots. With the default `--parallel 4` and `--ctx-size 262144`:

```
262144 / 4 = 65536 tokens per slot
```

Each individual request is limited to 65,536 tokens regardless of the total
context configured. Coding agents routinely send 80K–130K token prompts
(project context + conversation history), which exceeds a single slot's
capacity.

The llama-server startup log confirms the issue:

```
W llama_context: n_ctx_seq (65536) < n_ctx_train (262144) --
  the full capacity of the model will not be utilized
```

**Solution:** Set a per-model `parallel` override for models that need large
per-request context. In `ansible/roles/llama_swap/defaults/main.yml`:

```yaml
- name: "qwen3-coder-next"
  file: "Qwen3-Coder-Next-UD-Q4_K_M.gguf"
  ctx_size: 262144
  parallel: 1        # 262144 / 1 = full context per request
  backend: rocm
  ttl: 900
```

The template emits a `--parallel` flag after the macro flags, which overrides
the macro's default `--parallel 4` (last flag wins in llama-server).

**Trade-offs:**

| Parallel | Tokens/Slot | Concurrent Requests | KV Cache |
|----------|-------------|---------------------|----------|
| 4 | 65,536 | 4 | ~8 GB |
| 2 | 131,072 | 2 | ~8 GB |
| 1 | 262,144 | 1 | ~8 GB |

Total KV cache memory stays the same — it's just partitioned differently.
For coding agents that send long contexts but rarely need concurrency,
`--parallel 2` is the sweet spot.

**Diagnosis commands:**

```bash
# Check per-slot context in llama-server startup
journalctl -u llama-swap --since "1 hour ago" | grep "n_ctx_seq"

# Check for context exceeded errors in LiteLLM
journalctl -u litellm --since "1 hour ago" | grep "exceeds the available context size"

# Check request log for failures
tail -50 /var/log/litellm/requests.jsonl | python3 -c "
import sys, json
for line in sys.stdin:
    entry = json.loads(line.strip())
    if 'error' in entry:
        print(f\"{entry['ts']} model={entry['model']} error={entry['error'][:120]}\")
"
```

**Affected models:** Any model with `ctx_size` larger than the default
`--parallel` can accommodate per slot. As of this writing, only
`qwen3-coder-next` (262K context) is affected — the other models use 131K
or less, which at `--parallel 4` gives 32K+ per slot, sufficient for
typical chat/completion requests.
