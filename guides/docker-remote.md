# Remote Docker Access

Connect a laptop Docker client to the lab server API on **TCP 2376** with mTLS.
Server model and cert layout: [docs/docker.md](../docs/docker.md).

> Hostname `framework` is an example—use your host or IP.

## Prerequisites

- Lab Ansible run completed (`docker_tls` role)
- Docker CLI (or Docker Desktop / Colima) on the client
- SSH access to copy certificates once

## 1. Create cert directory

**Linux / macOS / Git Bash / WSL:**

```bash
mkdir -p ~/.docker/certs/framework
chmod 700 ~/.docker/certs
```

**PowerShell:**

```powershell
New-Item -ItemType Directory -Force -Path "$env:USERPROFILE\.docker\certs\framework"
```

## 2. Copy certificates from the server

The role deploys the client bundle to the server user's `~/.docker/`. Copy only
these three files; never copy `ca-key.pem` or `server-key.pem` to a client.

**Linux / macOS:**

```bash
# Replace user and host
scp user@framework:/home/user/.docker/ca.pem ~/.docker/certs/framework/
scp user@framework:/home/user/.docker/cert.pem ~/.docker/certs/framework/
scp user@framework:/home/user/.docker/key.pem ~/.docker/certs/framework/
chmod 400 ~/.docker/certs/framework/key.pem
chmod 444 ~/.docker/certs/framework/ca.pem ~/.docker/certs/framework/cert.pem
```

**PowerShell (OpenSSH client):**

```powershell
scp user@framework:/home/user/.docker/ca.pem $env:USERPROFILE\.docker\certs\framework\
scp user@framework:/home/user/.docker/cert.pem $env:USERPROFILE\.docker\certs\framework\
scp user@framework:/home/user/.docker/key.pem $env:USERPROFILE\.docker\certs\framework\
```

WinSCP: download the three PEMs into `C:\Users\<you>\.docker\certs\framework\`.

Treat `key.pem` as a **host-control secret**.

Docker contexts import a private copy of TLS material. If the context already
exists, update it after replacing these files:

```bash
docker context update framework \
  --docker "host=tcp://framework:2376,ca=$HOME/.docker/certs/framework/ca.pem,cert=$HOME/.docker/certs/framework/cert.pem,key=$HOME/.docker/certs/framework/key.pem"
```

PowerShell uses the same `docker context update` command with the paths shown in
the context-creation example below.

## 3. Create a Docker context

Skip creation if you updated an existing context above.

**Unix shell:**

```bash
docker context create framework \
  --description "Framework Desktop Lab Server" \
  --docker "host=tcp://framework:2376,ca=$HOME/.docker/certs/framework/ca.pem,cert=$HOME/.docker/certs/framework/cert.pem,key=$HOME/.docker/certs/framework/key.pem"
```

**PowerShell:**

```powershell
docker context create framework `
  --description "Framework Desktop Lab Server" `
  --docker "host=tcp://framework:2376,ca=$env:USERPROFILE\.docker\certs\framework\ca.pem,cert=$env:USERPROFILE\.docker\certs\framework\cert.pem,key=$env:USERPROFILE\.docker\certs\framework\key.pem"
```

## 4. Test

```bash
docker context use framework
docker info
docker ps
```

You should see the **remote** host, not local Desktop.

## Day-to-day use

```bash
docker context use framework   # remote
docker context use default     # local
docker context ls
```

Optional aliases (bash/zsh): `docker-remote` / `docker-local` → `docker context use …`.

PowerShell profile example:

```powershell
function docker-remote { docker context use framework }
function docker-local  { docker context use default }
```

Env-var alternative (instead of context):

```bash
export DOCKER_HOST=tcp://framework:2376
export DOCKER_TLS_VERIFY=1
export DOCKER_CERT_PATH=$HOME/.docker/certs/framework
```

## Clients using Colima

[Colima](https://github.com/abiosoft/colima) runs a local Linux VM and exposes Docker
via a **`colima` context** (not Docker Desktop). Lab remote access is still a normal
TLS context; Colima only changes day-to-day switching.

**Why point Colima’s CLI at this host:** native **linux/amd64** builds and multi-platform
images without Rosetta/qemu-on-Mac workarounds — see
[decisions.md](../docs/decisions.md#remote-docker-from-apple-silicon--colima).

### One-time setup

1. Install Docker CLI + Colima (e.g. Homebrew: `brew install docker colima`).
2. Optionally start local Docker: `colima start` (creates/activates context `colima`).
3. Follow **§1–§3 above** to copy certs and create the `framework` context. You can do
   this even if Colima is stopped—the secure endpoint is plain TCP to the lab host.

```bash
docker context ls
# Expect something like:
#   colima      … unix:///…/colima/docker.sock
#   framework   … tcp://framework:2376
```

### Switch between Colima and the lab

```bash
docker context use framework   # lab server (ROCm host) — Colima need not be running
docker context use colima      # local Colima VM
docker info                    # confirm Name / Operating System
```

Prefer **`colima`**, not `default`, for local Docker. `default` often points at
`unix:///var/run/docker.sock`, which may not exist when only Colima supplies the engine.

Optional aliases:

```bash
alias docker-remote='docker context use framework'
alias docker-local='docker context use colima'
```

### Do not leave DOCKER_* env vars set

If the shell has `DOCKER_HOST` / `DOCKER_TLS_VERIFY` / `DOCKER_CERT_PATH` exported
(from Colima docs, shell profiles, or a prior remote session), they **override** the
active context and can pin you to the wrong endpoint:

```bash
unset DOCKER_HOST DOCKER_TLS_VERIFY DOCKER_CERT_PATH
docker context use framework
docker info
```

### Notes

- Restarting Colima (`colima stop` / `start`) only affects the **local** `colima`
  context. The `framework` context is independent.
- `colima nerdctl` is a separate client; use the Docker CLI + contexts for lab TLS.
- GPU ROCm containers must run on the **lab** host (`framework` context or SSH +
  `gpu-docker`)—Colima’s VM has no Strix Halo GPU.

## GPU workloads (on the remote host)

```bash
docker context use framework
docker run --rm --device /dev/kfd --device /dev/dri \
  --security-opt seccomp=unconfined \
  --group-add $(ssh user@framework 'getent group render | cut -d: -f3') \
  rocm/pytorch:latest rocminfo
```

Or SSH in and use `gpu-docker` on the server.

## Troubleshooting

| Symptom | Check |
|---------|--------|
| Connection refused | `nc -zv framework 2376` or `Test-NetConnection framework -Port 2376`; SSH + UFW on server |
| Certificate errors | All three PEMs present; permissions on `key.pem`; SANs match hostname/IP you use |
| Wrong context | `docker context ls` — active row has `*` |
| Colima still hits local VM | `docker context use framework`; `unset DOCKER_HOST DOCKER_TLS_*`; not `default` for local—use `colima` |
| Windows paths in WSL | Use WSL home `~/.docker/...`, not `C:\...` mixed paths |
| Docker Desktop not running (Windows/mac) | Start Desktop if the client needs it for the CLI; context still targets remote TCP. Colima users: Desktop not required |

Full server-side TLS diagnosis: [docs/docker.md](../docs/docker.md).
