# Getting Started

Fresh install path for the Framework Desktop lab server (Ubuntu 26.04 LTS).

Two phases: (1) bootstrap scripts, (2) Ansible. **~45 minutes + model downloads.**

## Prerequisites

- Ubuntu 26.04 LTS Server, network, root/sudo
- SSH key from your laptop (`ssh-keygen -t ed25519` if needed; `ssh-copy-id user@server`)

The following steps are to be completed on the target machine (a Framework desktop as described in the README)

## 1. Clone

```bash
cd ~
git clone <repository-url> setup
cd setup
```

## 2. Configure

```bash
cp bootstrap/config.example.sh bootstrap/config.sh
cp ansible/inventory/group_vars/all/local.example.yml ansible/inventory/group_vars/all/local.yml
# edit both
```

| File | Critical settings |
|------|-------------------|
| `bootstrap/config.sh` | `TIMEZONE`, `HOSTNAME`, `USERNAME`, client `SSH_PUBLIC_KEY` (unless already installed) |
| `local.yml` | `admin_user` (match `USERNAME`), `firewall_lan_subnet`, `litellm_master_key` (`openssl rand -hex 32`) |

Playbook **fails** if sentinel `CHANGE_ME` values remain. See [SECURITY.md](SECURITY.md).

## 3. Expand root LV (if needed)

```bash
sudo lvextend -l +100%FREE /dev/mapper/ubuntu--vg-ubuntu--lv
sudo resize2fs /dev/mapper/ubuntu--vg-ubuntu--lv
```

## 4. Bootstrap

```bash
cd ~/setup/bootstrap
sudo ./01-system-prep.sh
sudo reboot
```

After the reboot, reconnect to the server (or sign in at its console), then run:

```bash
cd ~/setup/bootstrap
sudo ./02-user-ssh.sh
```

Before ending the current server session, verify access **from your client
machine** (using the server's LAN IP or resolvable hostname):

```bash
ssh -o PasswordAuthentication=no -o KbdInteractiveAuthentication=no \
    <username>@<server-ip-or-hostname>   # must work before Ansible
```

Details: [bootstrap/README.md](bootstrap/README.md). SSH issues: [docs/ssh.md](docs/ssh.md).

## 5. Ansible

```bash
cd ~/setup/ansible
ansible-playbook playbooks/site.yml
```

Installs containers, ROCm, NPU tooling, llama-swap stack, Open WebUI, LiteLLM,
Lemonade, firewall, Docker TLS, helpers, monitoring, and ~112 GB of GGUF models.
Tags/roles: [ansible/README.md](ansible/README.md). Duration often 15–30 minutes
plus downloads.

## 6. Reboot

Required for TTM / memlock:

```bash
sudo reboot
```

## 7. Verify

```bash
cd ~/setup
sudo ./verify-system.sh   # hard gate: exit 1 if any required check fails
```

Checks GPU/NPU, services, LiteLLM auth (401 without key; Bearer works), model
lists, one chat completion, Open WebUI, Lemonade, GGUFs, Docker TLS, UFW, groups.

Optional drill-down:

```bash
rocm-smi --showproductname
gpu-status
flm validate
export LITELLM_KEY="$(grep litellm_master_key ansible/inventory/group_vars/all/local.yml | awk '{print $2}' | tr -d '"')"
curl -s -H "Authorization: Bearer $LITELLM_KEY" http://localhost:4000/v1/models | jq '.data[].id'
gpu-docker rocm/rocm-terminal rocminfo | grep gfx1151
```

Override smoke-test model/timeout: `VERIFY_FAST_MODEL=… VERIFY_COMPLETION_TIMEOUT=300 ./verify-system.sh`

Deeper ops: [guides/inference-ops.md](guides/inference-ops.md).

## 8. From the LAN

Point clients at LiteLLM with the master key: [guides/clients.md](guides/clients.md).
Service map: [docs/architecture.md](docs/architecture.md).

**Frontier models (optional):** The LiteLLM gateway can also route to remote models
through OpenRouter (GLM-5.2, Claude Sonnet 4, GPT-4.1, DeepSeek V3, etc.) for a
per-token fee. Set up your OpenRouter API key: [guides/openrouter.md](guides/openrouter.md).

## Checklist

- [ ] SSH key auth works
- [ ] Bootstrap + Ansible completed; rebooted
- [ ] `rocm-smi` / `amd-ttm` / `flm validate` OK
- [ ] Models listed on :8080 and :4000 (with Bearer)
- [ ] Open WebUI loads; sample completion works
- [ ] LAN client works with master key
- [ ] Docker TLS usable from a laptop if needed ([guides/docker-remote.md](guides/docker-remote.md))

## Problems

| Symptom | Where |
|---------|--------|
| LiteLLM 401 | [docs/troubleshooting.md](docs/troubleshooting.md), SECURITY key rotation |
| GPU / NPU missing | [docs/rocm.md](docs/rocm.md), [docs/npu.md](docs/npu.md) |
| Inference down | `systemctl status llama-swap litellm`; [guides/inference-ops.md](guides/inference-ops.md) |
| Disk full | `df -h`; extend LV as in step 3 |

Map of all docs: [docs/README.md](docs/README.md) · [guides/README.md](guides/README.md).
