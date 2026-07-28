# ROCm / GPU

Ubuntu 26.04 provides ROCm from its repositories. This host uses **gfx1151**
(Radeon 8060S on Strix Halo). Design choice browser: [decisions.md](decisions.md).
Inference stack: [inference.md](inference.md). Containers: [docker.md](docker.md).

## What the `rocm` role does

Run via `ansible-playbook playbooks/site.yml` (or `--tags rocm`).

| Step | Outcome | Check |
|------|---------|--------|
| `apt install rocm` | HIP/ROCr, rocm-smi, rocminfo, hipcc, device libs | `which rocminfo` |
| Assert module + devices | `amdgpu` loaded; `/dev/kfd`, `/dev/dri` | `lsmod \| grep amdgpu` |
| Groups | `admin_user` ∈ `render`, `video` | `groups` |
| `pipx install amd-debug-tools` | `amd-ttm` for UMA sizing | `which amd-ttm` |
| TTM | GPU-accessible RAM set to `ttm_size_gb` (default **100**) | `amd-ttm` |
| `rocminfo` assert | **gfx1151** present | `rocminfo \| grep gfx1151` |
| Helper | `/usr/local/bin/gpu-status` | `gpu-status` |

Variable: `ttm_size_gb` in `group_vars` (default 100). Reboot after first TTM change
so the allocation sticks (see GETTING-STARTED).

## Verify

```bash
rocminfo | grep gfx1151
rocm-smi --showproductname
amd-ttm
gpu-status
ls -la /dev/kfd /dev/dri
groups   # should include render, video
```

### GPU containers

```bash
gpu-docker rocm/rocm-terminal rocminfo | grep gfx1151
# or: RENDER_GID=$(getent group render | cut -d: -f3)
# docker run --rm --device /dev/kfd --device /dev/dri \
#   --security-opt seccomp=unconfined --group-add $RENDER_GID rocm/rocm-terminal rocminfo
```

Compose pattern and TLS remote Docker: [docker.md](docker.md), [guides/docker-remote.md](../guides/docker-remote.md).

### Inference on GPU

Host stack is llama-swap + ROCm/Vulkan llama-server (not ad-hoc `hipcc` apps). Smoke:

```bash
curl -s http://localhost:8080/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{"model":"nemotron-3-nano:4b","messages":[{"role":"user","content":"hi"}]}' | jq .
```

Backend env (`HSA_OVERRIDE_GFX_VERSION`, `AMD_VULKAN_ICD`, …): [decisions.md](decisions.md).
Rough rates: [inference.md](inference.md#performance-reference). Measure: `./bench-inference.py`.

With TTM 100GB, models up to roughly that size can sit entirely in GPU-visible UMA.

## Troubleshooting

| Symptom | What to try |
|---------|-------------|
| Low-power / idle GPU warnings | Normal when idle; load wakes the GPU |
| `rocminfo` missing gfx1151 | Log out/in after group add; confirm `amdgpu` and devices; re-run role |
| OOM on large models | `amd-ttm` (raise toward 100GB if lower); free other RAM/GPU jobs; reboot after TTM change |
| Container can’t see GPU | Pass `/dev/kfd` + `/dev/dri`, `--group-add` render GID, `seccomp=unconfined`; or `gpu-docker` |

## Manual reinstall (appendage)

Only if you skipped the role or need a clean redo:

```bash
sudo apt install rocm pipx
sudo usermod -aG render,video "$USER"   # then re-login
pipx install amd-debug-tools
amd-ttm --set 100
sudo reboot
# re-check Verify section
```

Prefer re-running Ansible: `cd ansible && ansible-playbook playbooks/site.yml --tags rocm`.

## References

- [AMD ROCm on Radeon/Ryzen](https://rocm.docs.amd.com/projects/radeon-ryzen/en/latest/)
- [Canonical ROCm partnership](https://canonical.com/blog/canonical-amd-rocm-ai-ml-hpc-libraries)
- [AI inference on Ryzen AI Max (UMA)](https://rocm.blogs.amd.com/artificial-intelligence/ryzen-uma-llm/README.html)
