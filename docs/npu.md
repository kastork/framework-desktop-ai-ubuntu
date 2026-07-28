# NPU / FastFlowLM

Strix Halo **XDNA2** (50 TOPS). Kernel 7.0 includes `amdxdna`. This project uses
**FastFlowLM** (`flm`) for optional low-power text inference; it is **not** the default
LAN chat path (that is llama-swap / LiteLLM on GPU). Policy: [decisions.md](decisions.md).

## What the `npu` role does

Run via site playbook (or appropriate tags on the `npu` role).

| Step | Outcome | Check |
|------|---------|--------|
| lemonade-team PPA | Sources for XRT / stack packages (skipped if already present) | `/etc/apt/sources.list.d/lemonade-team-*` |
| Packages | `libxrt-npu2`, `amdxdna-dkms` | `lsmod \| grep amdxdna` |
| Memlock | `/etc/security/limits.d/99-amdxdna.conf` unlimited soft/hard | `ulimit -l` → unlimited (new session) |
| FastFlowLM | Checksum-verified, pinned Ubuntu 26.04 `.deb` from GitHub Releases | `which flm` |
| Validate | `flm validate` as `admin_user` (non-fatal display) | `flm validate` |
| Device | Expect `/dev/accel/accel0` (may need reboot) | `ls /dev/accel/accel0` |

Port **13306** is firewalled for LAN when you choose to serve; **no systemd unit** is
installed for FLM by default—start manually when needed ([architecture.md](architecture.md)).

## Verify

```bash
lsmod | grep amdxdna
ls -la /dev/accel/accel0
ulimit -l          # unlimited after re-login/reboot if limits file is new
flm validate
```

Expected shape of `flm validate` (versions vary):

```
[Linux]  Kernel: 7.0.x
[Linux]  NPU: /dev/accel/accel0
[Linux]  NPU FW Version: 1.1.x
[Linux]  Memlock Limit: infinity
```

## Day-to-day use

```bash
flm list
flm run llama3.2:1b
flm serve llama3.2:1b --host 0.0.0.0 --port 13306
```

Optional always-on unit: [guides/inference-ops.md](../guides/inference-ops.md)
(FastFlowLM section).

### NPU vs GPU (lab practice)

| | NPU + FastFlowLM | GPU + llama-swap |
|--|------------------|------------------|
| Fit | Small models, always-on, low power | Large models, throughput |
| Order-of-mag speed | ~15–20 tok/s (small models) | see [inference.md](inference.md) |
| Memory | NPU tile limits | UMA via TTM (~100GB class) |

### Images vs Lemonade

Image generation is **Lemonade** (`lemond`, :13305) from the `llama_swap` role, not
FastFlowLM. Ops: [guides/inference-ops.md](../guides/inference-ops.md).

## Troubleshooting

| Symptom | What to try |
|---------|-------------|
| `FastFlowLM not installed` | Update the checkout and rerun `ansible-playbook playbooks/site.yml --tags npu`; the role installs the pinned upstream release `.deb` and now fails visibly if installation fails |
| `flm validate` device error | `ls /dev/accel/accel0`; `lsmod \| grep amdxdna`; `ulimit -l`; reboot after memlock/package install |
| “No such device with index 0” | XRT path: `xrt-smi examine` if present; reinstall `libxrt-npu2` |
| Firmware mismatch | `flm validate` FW line; `sudo apt update && sudo apt upgrade` for 1.1.x-class firmware |
| Limits still capped | New login required for `/etc/security/limits.d/`; don’t only test in an old SSH session |

## Manual reinstall (appendage)

```bash
sudo add-apt-repository -y ppa:lemonade-team/stable   # if missing
sudo apt update
sudo apt install libxrt-npu2 amdxdna-dkms
# Download the Ubuntu 26.04 amd64 .deb from the latest FastFlowLM GitHub release,
# then install it with: sudo apt install ./fastflowlm_*_ubuntu26.04_amd64.deb
sudo tee /etc/security/limits.d/99-amdxdna.conf >/dev/null <<'EOF'
* soft memlock unlimited
* hard memlock unlimited
EOF
sudo reboot
# then: flm validate
```

Prefer Ansible: re-run the `npu` role rather than forking package state by hand.

## References

- [FastFlowLM install (Linux)](https://fastflowlm.com/docs/install_lin/)
- [AMD XDNA driver](https://github.com/amd/xdna-driver)
- [Lemonade server](https://lemonade-server.ai/)
