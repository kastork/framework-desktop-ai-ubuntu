# SSH (lab install)

Password authentication is **disabled** by `bootstrap/02-user-ssh.sh`. Keys are
required before and after bootstrap. Full install path:
[GETTING-STARTED.md](../GETTING-STARTED.md).

## Client quick path

Generate a key on the client if needed:

```bash
ssh-keygen -t ed25519 -C "you@example.com"   # if needed
cat ~/.ssh/id_ed25519.pub
```

Before bootstrap, either paste that public key into `SSH_PUBLIC_KEY` in
`bootstrap/config.sh`, or, if the target user already exists and accepts a
password temporarily, install it directly:

```bash
ssh-copy-id user@server-ip
```

After bootstrap, verify key-only access without allowing a password fallback:

```bash
ssh -o PasswordAuthentication=no -o KbdInteractiveAuthentication=no user@server-ip
```

Optional `~/.ssh/config`:

```
Host framework
    HostName <server-ip-or-hostname>
    User <username>
    IdentityFile ~/.ssh/id_ed25519
    ServerAliveInterval 60
```

## What the server applies

`/etc/ssh/sshd_config.d/00-framework-hardening.conf` (via bootstrap):

```
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
```

Ubuntu defaults keep pubkey auth, TCP forwarding, and sftp. Firewall allows SSH
(`firewall` role). Only key-based login for interactive users.

## Troubleshooting

| Symptom | Check |
|---------|--------|
| Still asked for the server account password | Key authentication failed; use the key-only verification command above, check `~/.ssh/authorized_keys` on the server, permissions (`700` for `.ssh`, `600` for `authorized_keys`), and the client's selected key (`ssh -v`) |
| Asked for the private key passphrase | Normal if the client key is passphrase-protected; this is not the server account password |
| Permission denied (publickey) | Username; `ssh -v`; agent loaded (`ssh-add -l`) |
| Connection refused | `sshd` up; UFW allows 22; correct IP |
| Worked then failed after bootstrap | Password auth intentionally off—confirm pubkey still installed for the new/locked-down user |

For multi-key or organization-wide CA SSH, use standard OpenSSH docs—this project
does not automate certificate SSH auth.
