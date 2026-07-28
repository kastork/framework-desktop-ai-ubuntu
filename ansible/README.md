# Ansible

Playbooks and roles after bootstrap. Full install path:
[GETTING-STARTED.md](../GETTING-STARTED.md).

## Prerequisites

Bootstrap scripts done; Ansible installed; sudo/SSH OK;
`inventory/group_vars/all/local.yml` filled (from `local.example.yml`).

## Layout

```
ansible/
├── ansible.cfg
├── inventory/hosts.yml
├── inventory/group_vars/all/
│   ├── all.yml              # shared defaults
│   ├── local.example.yml    # template
│   └── local.yml            # personal (gitignored)
├── playbooks/site.yml
└── roles/                   # docker, podman, rocm, npu, llama_swap,
                             # litellm, firewall, docker_tls, dev_tools,
                             # opencode, monitoring
```

## Roles (summary)

| Role | What it owns |
|------|----------------|
| `docker` | Docker CE, daemon logging/storage, docker group, ufw-docker |
| `podman` | Podman + compose, registries |
| `rocm` | `apt` ROCm, render/video groups, TTM, `gpu-status`, gfx1151 assert |
| `npu` | XDNA packages, memlock, FastFlowLM |
| `llama_swap` | llama-server (ROCm+Vulkan), llama-swap, models, Open WebUI, Lemonade/`lemond` |
| `litellm` | Gateway config, logger, systemd unit, OpenRouter hooks |
| `firewall` | UFW: SSH, 2376, inference ports from `firewall_lan_subnet` |
| `docker_tls` | mTLS for Docker API port 2376, client certs |
| `dev_tools` | `uv`, `gpu-docker` / `gpu-podman`, profile helpers |
| `opencode` | OpenCode TUI + `/etc/opencode/opencode.json` |
| `monitoring` | htop/btop/nvtop/amdgpu_top, etc. |

Details live in each role’s `tasks/` and `defaults/`. Policy: [docs/decisions.md](../docs/decisions.md).

## Usage

```bash
cd ansible
ansible-playbook playbooks/site.yml                # fresh host: use the full playbook
ansible-playbook playbooks/site.yml --check
ansible-playbook playbooks/site.yml --tags firewall,containers  # fresh container-only install
ansible-playbook playbooks/site.yml --tags security             # rerun; requires Docker
ansible-playbook playbooks/site.yml --tags docker-tls           # rerun; requires Docker
ansible-playbook playbooks/site.yml --tags litellm              # rerun; requires Docker
ansible-playbook playbooks/site.yml -vv
```

Idempotent: re-runs should report ok/changed only where needed.

## Variables

Personal (required):

```yaml
# local.yml
admin_user: "you"
firewall_lan_subnet: "192.168.0.0/24"
litellm_master_key: "<openssl rand -hex 32>"
```

Shared defaults: `all.yml` (`install_docker`, `install_podman`, image lists, ports).
Site playbook refuses unchanged `CHANGE_ME` sentinels.

## After the playbook

- Verify with `../verify-system.sh` and [guides/inference-ops.md](../guides/inference-ops.md)
- Helpers: `gpu-docker`, `gpu-podman`, `gpu-status`
- Remote Docker clients: [guides/docker-remote.md](../guides/docker-remote.md)

## Troubleshooting

| Issue | Action |
|-------|--------|
| Docker repo/GPG | Check network; re-run `--tags firewall,docker` |
| TLS broken | `sudo rm -rf /etc/docker/certs` then `--tags docker-tls` |
| Firewall | `sudo ufw status verbose`; set subnet in `local.yml` and re-apply firewall tag |

Role-specific resets: see [docs/docker.md](../docs/docker.md), [docs/rocm.md](../docs/rocm.md), [docs/npu.md](../docs/npu.md).
