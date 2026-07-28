# Remote Access (IDE)

Lab-specific notes for developing **on this host** over SSH. Generic product
docs: [VS Code Remote SSH](https://code.visualstudio.com/docs/remote/ssh),
[JetBrains Gateway](https://www.jetbrains.com/remote-development/).

Server SSH/hardening: [ssh.md](ssh.md). Bootstrap: `bootstrap/02-user-ssh.sh`.
Inference clients (no full IDE): [guides/clients.md](../guides/clients.md).

## Modes

| Mode | When |
|------|------|
| Plain SSH | Terminal, scp/rsync, port forwards |
| VS Code Remote - SSH | Full VS Code UI; extensions on server |
| JetBrains Gateway | IntelliJ/PyCharm thin client |
| OpenCode on server | TUI agent: [guides/opencode-setup.md](../guides/opencode-setup.md) |

## SSH client config

```
Host framework
    HostName <ip-or-hostname>
    User <username>
    IdentityFile ~/.ssh/id_ed25519
    ServerAliveInterval 60
```

## GPU and containers from a remote IDE

- Prefer containers started **on the server** (`gpu-docker` / device flags)—see
  [docker.md](docker.md).
- Host is UMA Strix Halo: large models take real RAM/TTM; leave headroom when
  indexing multi-GB trees while inference is loaded.
- Remote-Containers / Dev Containers: Docker on this host (socket or TLS context);
  ensure `render`/`video` membership for GPU workloads.
- Laptop Docker remote API: [guides/docker-remote.md](../guides/docker-remote.md).

## Performance tips (LAN)

- Prefer wired or solid Wi‑Fi; avoid huge workspace sync over weak links
- Exclude large GGUF trees (`/home/models`) from IDE indexes when possible
- JetBrains backends live under the user home—prune old IDE versions if disk fills

## Multi-user

Create separate Linux accounts; add each to `docker` / `render` / `video` as
needed via Ansible vars (`docker_users`, etc.) rather than ad-hoc groups when
re-provisioning.
