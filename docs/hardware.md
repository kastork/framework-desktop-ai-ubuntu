# Hardware

Framework Desktop with **AMD Ryzen AI Max+ 395** (Strix Halo). Lab topology and
software stack: [architecture.md](architecture.md), [decisions.md](decisions.md).

## CPU

| | |
|--|--|
| Arch | Zen 5 |
| Config | 16 cores / 32 threads, boost to ~5.1 GHz |
| TDP | ~120 W (boost ~140 W class) |

## GPU — Radeon 8060S

| | |
|--|--|
| Arch | RDNA 3.5, 40 CU / 2560 SPs, 32 MB MALL |
| ROCm id | **gfx1151** |
| Display | HDMI 2.1, 2× DP 2.1 |
| Linux | in-tree `amdgpu` (Ubuntu 26.04 / kernel 7.x) |

Setup: [rocm.md](rocm.md).

## NPU — XDNA2

| | |
|--|--|
| Peak | 50 TOPS |
| Device | `/dev/accel/accel0` when live |
| Linux | `amdxdna` in kernel 7.x |

Optional inference path: [npu.md](npu.md). Default heavy LLM traffic is GPU.

## Memory

| | |
|--|--|
| Capacity | **128 GB** LPDDR5x-8000 |
| Model | **Unified (UMA)** — shared CPU/GPU, no discrete VRAM pool |

Platform implication: large GGUFs can live in one address space; bandwidth is shared.
This lab sets TTM so the GPU can claim on the order of **100 GB** (`ttm_size_gb`) —
see [rocm.md](rocm.md).

## Host I/O (Framework Desktop class)

- Video: HDMI 2.1, 2× DP 2.1; USB4 ×2; USB-A ×2; 5GbE; audio combo  
- Storage: M.2 NVMe (PCIe 4.x); model store for this project often a dedicated volume at `/home/models`  
- Chassis: compact (~4.5 L), active cooling — watch thermals under sustained inference  
- RAM is soldered (not user-upgradable)

## Support posture on this lab (Ubuntu 26.04)

| Area | Posture |
|------|---------|
| CPU, GPU devices, storage, USB, Ethernet | Production day-to-day |
| ROCm userspace from Ubuntu repos | Used as the supported path here ([decisions.md](decisions.md)) — not always AMD’s absolute newest toolchains |
| NPU inference tooling | Works via FastFlowLM; smaller ecosystem than GPU/llama.cpp |
| Bandwidth under mixed CPU+GPU load | Plan jobs; don’t assume discrete-GPU isolation |

## References

- Framework Desktop product specs / community notes  
- AMD ROCm Radeon/Ryzen docs and Ryzen AI Max UMA LLM material (linked from [rocm.md](rocm.md))
