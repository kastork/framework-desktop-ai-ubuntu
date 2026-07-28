# Design Decisions

Stable rationale for configuration choices. These are **not** setup steps—the
playbook applies them. For *when* something changed, see [CHANGELOG.md](CHANGELOG.md).

## Dual Docker + Podman

**Docker** is the default for GPU workloads and remote IDE/container tooling
(industry standard, Compose, widest client support).

**Podman** is also installed for daemonless/rootless use, better systemd integration,
and Kubernetes YAML (`podman play kube`) when preferred.

Both share OCI image format but **separate storage**—images must be pulled per runtime.
`install_podman: false` skips Podman if undesired.

## ROCm from Ubuntu packages (not AMD edge stack)

Ubuntu 26.04 ships ROCm and an in-kernel `amdgpu` suitable for gfx1151 (Strix Halo).
This project uses `apt install rocm` via Ansible rather than manual DKMS / bleeding-edge
AMD installers—fewer moving parts on a fast-moving platform. Tradeoff: not always at
AMD’s absolute latest ROCm release.

## llama-swap (not Ollama)

Ollama’s bundled ROCm libraries failed to detect gfx1151 reliably. Replaced by
**llama-swap + llama-server** with explicit ROCm and Vulkan backends, Open WebUI for
browser chat, LiteLLM re-pointed at llama-swap. Result: controllable hybrid backends
and a proper LAN UI.

## Hybrid Vulkan + ROCm backends

Two llama-server binaries under `/opt/llama-server/bin/`:

- **`llama-server-vulkan`** — built with `GGML_VULKAN=ON`. Fastest at standard/short context. Uses RADV Mesa on unified memory.
- **`llama-server-rocm`** — pre-built gfx1151 binary from [lemonade-sdk/llamacpp-rocm](https://github.com/lemonade-sdk/llamacpp-rocm) (bundles ROCm 7 libs). Fastest at extended context (64K+).

| Backend | Models | Why |
|---------|--------|-----|
| ROCm | `qwen3.5:35b`, `qwen3.6:27b`, `qwen3-coder-next` | Long context (131K–262K), large models — flash attention (`-fa on`) wins |
| Vulkan | `qwen3.5:9b`, `devstral-small-2`, `nemotron-3-nano:4b` | Short context, fast response — RADV memory efficiency wins |

Flash attention is ROCm-specific (Vulkan models omit it). Assignment lives in
`/etc/llama-swap/config.yaml` (role templates).

### Key flags (all models unless noted)

| Flag | Purpose |
|------|---------|
| `-ngl 999` | Offload all layers to GPU |
| `--no-mmap` | Avoid CPU/GPU contention on unified memory |
| `-fa on` | Flash attention — ROCm only |
| `--cache-type-k/v q8_0` | Quantize KV cache — halves KV memory vs fp16 |
| `--jinja` | Jinja2 chat templates — required for thinking models |
| `--parallel 4` | Concurrent slots (overridable; see troubleshooting) |
| `--ctx-size N` | Per-model VRAM budget |

### Backend environment

| Variable | Backend | Purpose |
|----------|---------|---------|
| `HSA_OVERRIDE_GFX_VERSION=11.5.1` | ROCm | GPU target for ROCm runtime |
| `ROCBLAS_USE_HIPBLASLT=1` | ROCm | hipBLASLt GEMM performance |
| `AMD_VULKAN_ICD=RADV` | Vulkan | RADV over AMDVLK (faster on gfx1151) |

### Models and quantization

Sources: [unsloth](https://huggingface.co/unsloth) (Unsloth Dynamic 2.0 quantizations — superior accuracy) and
[lmstudio-community](https://huggingface.co/lmstudio-community). Most use **Q4_K_M** —
the best quality/size tradeoff at 4-bit. The exception is `nemotron-3-nano:4b` (**Q8_0**—
small enough that higher precision is cheap). Files in
`/home/models/` via `hf` CLI at provision time.

### MTP speculative decoding (deferred)

lemonade-sdk ROCm builds support MTP draft heads on Qwen3.5/3.6. **Not enabled** by
default for stability. Experiment per-model:

```
--spec-type draft-mtp --spec-draft-n-max 2 --parallel 1 --cache-ram 0
```

## LiteLLM as LAN programmatic front + master key

LiteLLM is the recommended OpenAI-compatible endpoint for IDEs/agents/scripts:
consistent naming, request logging, routes local models to llama-swap and optional
frontier models to OpenRouter.

**Master key (Bearer)** on port 4000 is required so anyone on the LAN cannot spend
OpenRouter credits. Key in gitignored `local.yml` as `litellm_master_key`. llama-swap
(:8080) stays open on the LAN for direct local use without auth—see SECURITY.md.

## Open WebUI auth disabled on trusted LAN

`WEBUI_AUTH=false` for a shared LAN instance without per-user account ceremony.
No per-user history segregation. To lock down: remove the flag from
`ansible/roles/llama_swap/templates/open-webui.service.j2` and create an admin on
first run.

## NPU optional / manual serve

FastFlowLM is installed as a CLI; port 13306 is firewalled for LAN but **not** started
as a systemd unit by default. Start with `flm serve` when needed. Lemonade may use NPU
for some image/routing paths without a separate FLM service.

## Lemonade scoped to image generation

Lemonade (`lemond` unit, :13305) provides SDXL image generation with auto accelerator
routing. Text LLMs go through llama-swap / LiteLLM, not Lemonade.

## Docker TLS on LAN (full Docker control)

Port 2376 with mTLS—not unencrypted 2375. Client certs grant **full Docker control** of
the host. Firewall limits to trusted subnet. Cert material is secret; regenerate via
`docker_tls` role / [docker.md](docker.md).

## Remote Docker from Apple Silicon / Colima

LAN clients often run Docker under **Colima** on Apple Silicon (local Linux VM,
arm64). This lab host is **AMD64**. Pointing the Docker CLI at the lab (`framework`
context over TLS) is useful when you need:

- **Native linux/amd64 builds** without qemu/binfmt emulation in the local VM
- **Multi-platform** (`buildx` / multi-arch) images with a real amd64 builder in the loop
- Avoiding **Rosetta** for amd64 Docker workloads on the Mac path

Apple has announced Rosetta’s eventual retirement; using a native amd64 machine for
amd64 images is more future-proof than depending on translation forever. How-to:
[guides/docker-remote.md](../guides/docker-remote.md) (Colima section).

## Ansible after minimal bootstrap

Phase 1: small shell bootstrap (prep + SSH). Phase 2: idempotent Ansible for everything
else—reproducible, taggable re-runs, secrets only in gitignored local config.
