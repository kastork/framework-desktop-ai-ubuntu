# Bootstrap Scripts

Minimal scripts to prepare a fresh Ubuntu 26.04 LTS system for Ansible management.

## Scripts

| Script | Purpose |
|--------|---------|
| `01-system-prep.sh` | Update system, install base packages, install Ansible |
| `02-user-ssh.sh` | Create user, configure SSH keys, harden SSH |

## Usage

```bash
cd ~/setup/bootstrap
cp config.example.sh config.sh   # one-time copy
nano config.sh                   # edit with your values
sudo ./01-system-prep.sh
sudo reboot
```

After reconnecting or signing back in at the server console:

```bash
cd ~/setup/bootstrap
sudo ./02-user-ssh.sh
```

After these complete, verify SSH works, then run the Ansible playbook:

```bash
cd ~/setup/ansible
ansible-playbook playbooks/site.yml
```

## Configuration

`config.sh` is gitignored. Copy it from the example and edit before running:

```bash
cp config.example.sh config.sh
nano config.sh
```

```bash
TIMEZONE="America/Your_City"
HOSTNAME="framework"
USERNAME="CHANGE_ME"
SSH_PUBLIC_KEY="ssh-ed25519 AAAA... your-client-key"
```

Copy `SSH_PUBLIC_KEY` from the client machine's public key file (normally
`~/.ssh/id_ed25519.pub`). It may be left empty only if the configured user
already has a non-empty `~/.ssh/authorized_keys`, for example after using
`ssh-copy-id` from the client.

## Prerequisites

- Ubuntu 26.04 LTS Server installed
- Network connectivity
- Root/sudo access
- SSH keys prepared on client machine (see `docs/ssh.md`)
