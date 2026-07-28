# Containers and Docker TLS

What the Ansible roles install and how to operate them. Design *why*:
[decisions.md](decisions.md#dual-docker--podman). Remote clients:
[guides/docker-remote.md](../guides/docker-remote.md). Publishing container
ports to the LAN: [guides/network-services.md](../guides/network-services.md).

IP examples (`192.168.x.x`) are placeholders—use your real subnet.

## Roles (source of truth)

| Role | Tags | Outcome |
|------|------|---------|
| `docker` | `docker`, `containers` | Docker CE, `daemon.json` log/storage, docker group, `ufw-docker`, common images |
| `docker_tls` | `docker-tls` | CA + server/client certs, TLS listener on **2376**, client certs in `~/.docker/` on server |
| `podman` | `podman`, `containers` | Podman + compose, registries, optional socket |
| `firewall` | `firewall` | UFW: SSH, **2376**, inference ports from `firewall_lan_subnet`, Docker bridge → :8080 |

```bash
cd ~/setup/ansible
# Include firewall on a fresh host because ufw-docker requires active UFW.
ansible-playbook playbooks/site.yml --tags firewall,docker
ansible-playbook playbooks/site.yml --tags docker-tls
ansible-playbook playbooks/site.yml --tags podman
ansible-playbook playbooks/site.yml --tags firewall
```

> **Note:** `docker_tls` **overwrites** `/etc/docker/daemon.json` after the `docker`
> role. The final config is the TLS-enabled template.

### Variables (see `group_vars/all/`)

- `install_docker` / `install_podman`
- `docker_users` / `podman_users` / `docker_tls_users`
- `docker_common_images` / `podman_common_images`
- `firewall_lan_subnet`, `firewall_inference_ports`
- `docker_tls_cert_dir` (default `/etc/docker/certs`)

## Docker API security model

- TLS only on **2376** (not 2375)
- Client certificate authentication (mTLS)
- UFW limits who can reach 2376
- Holding client certs = **full Docker control** of the host — treat as secrets ([SECURITY.md](../SECURITY.md))

### Certificate layout

```
Server /etc/docker/certs/
  ca.pem, server-cert.pem, server-key.pem  (+ CA key used by role generation)

Server user ~/.docker/   (deployed by role for docker_tls_users)
  ca.pem, cert.pem, key.pem

Client machines (typical)
  ~/.docker/certs/framework/{ca,cert,key}.pem
```

### Final `daemon.json` shape

```json
{
  "log-driver": "json-file",
  "log-opts": { "max-size": "10m", "max-file": "3" },
  "storage-driver": "overlay2",
  "hosts": ["unix:///var/run/docker.sock", "tcp://0.0.0.0:2376"],
  "tls": true,
  "tlsverify": true,
  "tlscacert": "/etc/docker/certs/ca.pem",
  "tlscert": "/etc/docker/certs/server-cert.pem",
  "tlskey": "/etc/docker/certs/server-key.pem"
}
```

Systemd override clears default `-H fd://` so `hosts` in `daemon.json` apply
(`docker.service.d/override.conf` — managed by the role).

### Reinstall: rotate or restore

**Recommended for a small number of clients:** keep the newly generated server
material and copy its new `ca.pem`, `cert.pem`, and `key.pem` to each client as
described in [the remote Docker guide](../guides/docker-remote.md). Existing
contexts must be updated because Docker imports its own copy of TLS material.
This rotation revokes every old client credential and avoids carrying the CA
private key onto the new installation.

**Restore the old CA only when client continuity is important.** Existing client
certificates remain valid when the new server trusts the same CA. Do not restore
the old server certificate: its SANs may contain the old IP address, and server
and client certificates are valid for only one year.

First verify the backup CA certificate and key match, and that an old client
certificate is still valid:

```bash
cd ~/lab-backup/docker-certs
openssl x509 -in ca.pem -pubkey -noout | openssl sha256
openssl pkey -in ca-key.pem -pubout | openssl sha256  # hashes must match
openssl verify -CAfile ca.pem cert.pem
openssl x509 -checkend 2592000 -noout -in cert.pem    # valid for 30+ days
```

Then preserve the newly generated material, restore only the old CA pair, and
let Ansible issue a server certificate with the current hostname and IP SANs:

```bash
sudo mv /etc/docker/certs /etc/docker/certs.generated
sudo install -d -m 0755 /etc/docker/certs
sudo install -o root -g root -m 0644 ~/lab-backup/docker-certs/ca.pem /etc/docker/certs/ca.pem
sudo install -o root -g root -m 0600 ~/lab-backup/docker-certs/ca-key.pem /etc/docker/certs/ca-key.pem
cd ~/setup/ansible
ansible-playbook playbooks/site.yml --tags docker-tls
```

Old clients signed by that CA should then connect without changes. The role also
creates a fresh client bundle in the server user's `~/.docker/`. Treat the old
CA private key as highly sensitive: it can mint credentials granting full Docker
control.

### Regenerate TLS material

Prefer re-running the role after removing generated certs if you need a full reset:

```bash
sudo rm -rf /etc/docker/certs
cd ~/setup/ansible && ansible-playbook playbooks/site.yml --tags docker-tls
# Redistribute client certs; recreate docker contexts on laptops
```

Manual openssl generation is omitted here—the role is canonical. See Docker’s
[protect the Docker daemon socket](https://docs.docker.com/engine/security/protect-access/)
if regenerating by hand.

### Server verify

```bash
sudo ss -tlnp | grep 2376
sudo ufw status | grep 2376
docker --tlsverify \
  --tlscacert=/etc/docker/certs/ca.pem \
  --tlscert=$HOME/.docker/cert.pem \
  --tlskey=$HOME/.docker/key.pem \
  -H=tcp://localhost:2376 info
```

Insecure `docker -H tcp://host:2376 info` should **fail**.

### Alternatives

- **SSH tunnel** for occasional access (no cert distribution): tunnel and point
  `DOCKER_HOST` at localhost. Poor fit for automation.
- **Regenerate / partnership clients:** new certs via role or openssl with unique CN per machine.

## ufw-docker (published container ports)

Docker’s `-p` can bypass UFW. The `docker` role installs `ufw-docker` so published
ports stay closed until you allow them. Recipes: [guides/network-services.md](../guides/network-services.md).

```bash
sudo ufw-docker allow <container> 8080/tcp
sudo ufw-docker status
sudo ufw-docker delete allow <container> 8080/tcp
```

## GPU containers

No special daemon GPU flags—pass devices at run time (or use wrappers):

```bash
gpu-docker rocm/rocm-terminal rocminfo | grep gfx

# Expanded form:
RENDER_GID=$(getent group render | cut -d: -f3)
docker run --rm --device /dev/kfd --device /dev/dri \
  --security-opt seccomp=unconfined --group-add $RENDER_GID \
  rocm/pytorch:latest
```

Podman rootless usually needs `video`/`render` groups and `--group-add keep-groups`.
Wrappers: `/usr/local/bin/gpu-docker`, `/usr/local/bin/gpu-podman`.

## Podman notes

- Rootless storage: `~/.local/share/containers` (separate from Docker’s `/var/lib/docker`)
- Optional Docker-compatible socket: `systemctl --user enable --now podman.socket`
- Prefer Docker for remote IDE GPU workflows unless you need rootless

## Troubleshooting (server)

```bash
sudo systemctl status docker
sudo journalctl -u docker -n 50
ls -la /dev/kfd /dev/dri
podman system info   # rootless setup
```

Cert diagnose: `openssl verify -CAfile ca.pem cert.pem`; compare modulus of cert/key.

## References

- [Docker TLS](https://docs.docker.com/engine/security/protect-access/)
- [Docker contexts](https://docs.docker.com/engine/context/working-with-contexts/)
- [Podman docs](https://docs.podman.io/)
- [ROCm containers](https://rocm.docs.amd.com/projects/install-on-linux/en/latest/how-to/docker.html)
