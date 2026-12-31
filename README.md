<div align="center">

# 🛡️ NVidiaShieldPro

**A 2015 NVIDIA SHIELD TV Pro, rooted and reborn as an always-on Docker host.**
LineageOS 22.2 / Android 15 on a **kernel-4.9 Tegra X1** — no reflash, no custom kernel.

<br/>

![LineageOS](https://img.shields.io/badge/LineageOS-22.2-1e8e3e?style=flat-square)
![Android](https://img.shields.io/badge/Android-15-3DDC84?style=flat-square&logo=android&logoColor=white)
![Kernel](https://img.shields.io/badge/kernel-4.9.141_aarch64-FCC624?style=flat-square&logo=linux&logoColor=black)
![Tegra](https://img.shields.io/badge/SoC-Tegra_X1_T210-76B900?style=flat-square&logo=nvidia&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-24.0.9-2496ED?style=flat-square&logo=docker&logoColor=white)

![last commit](https://img.shields.io/github/last-commit/Quadstronaut/NVidiaShieldPro?style=flat-square&logo=github)
![repo size](https://img.shields.io/github/repo-size/Quadstronaut/NVidiaShieldPro?style=flat-square)
![top language](https://img.shields.io/github/languages/top/Quadstronaut/NVidiaShieldPro?style=flat-square)

<br/>

[![Hardware](https://img.shields.io/badge/Hardware-2b2b2b?style=for-the-badge)](#hardware)
[![Operating System](https://img.shields.io/badge/OS-2b2b2b?style=for-the-badge)](#os)
[![Stack](https://img.shields.io/badge/Stack-2b2b2b?style=for-the-badge)](#stack)
[![Security](https://img.shields.io/badge/Security-2b2b2b?style=for-the-badge)](#security)

</div>

---

> [!NOTE]
> Every hardware and OS figure below is read **directly from the device over network ADB (`10.0.0.88:5555`)** — not copied from a spec sheet. Manufacturer specs that can't be read over ADB are marked **_(spec)_**. Personal identifiers (serial, full MAC, public IPv6) are redacted; the LAN IP `10.0.0.88` is kept on purpose.

<a id="hardware"></a>

## 🖥️ Hardware <sub>— verified via ADB @ 10.0.0.88</sub>

| | At a glance |
|---|---|
| 🧠 **SoC** | NVIDIA Tegra X1 (T210), Maxwell GM20B |
| ⚡ **CPU** | 4× Cortex-A57 @ **1.734 GHz**, `arm64-v8a` |
| 🎮 **GPU** | NVIDIA Tegra · OpenGL ES 3.2 · driver 495.00 |
| 🧮 **RAM** | 2.87 GiB + ~882 MiB zram swap |
| 💽 **Disk** | 465.8 GiB HDD · `/data` ext4 **447 GB (~444 GB free)** |
| 🌐 **Network** | Gigabit `eth0` @ **10.0.0.88** (Wi-Fi down) |
| 🌡️ **Idle** | CPU 33 °C · GPU 31 °C |

<details>
<summary><b>📋 Full hardware detail (identity · CPU · GPU · memory · storage · display · network · thermals)</b></summary>

### Identity
| Field | Value | Source |
|---|---|---|
| Model | `SHIELD Android TV` (NVIDIA) | `ro.product.model` |
| Device / variant | `foster` / `foster_e_hdd` — the **500 GB HDD Pro** | `ro.product.device`, `ro.product.name` |
| SoC | **NVIDIA Tegra X1 (T210)** — `tegraid=21.1.2.0.0` (chip `0x21` = T210) in the kernel cmdline | `/proc/cmdline`, `ro.board.platform=tegra` |
| Bootloader | `32.00.2019.50-t210-c5cc57a8`, **unlocked** (`androidboot.bllock=0`) | `/proc/cmdline` |
| Secure OS | TLK (Trusted Little Kernel), `androidboot.secureos=tlk` | `/proc/cmdline` |

### CPU — `/proc/cpuinfo` + `sysfs`
- **4 cores online** (`present = 0-3`, `online = 0-3`, cmdline `maxcpus=4`), and **every one is a Cortex-A57** (`CPU part 0xd07`, implementer `0x41` = ARM, ARMv8-A `v8l`).
- The device exposes only the 4× A57 cluster; nothing past `cpu3` is presented to the OS and all cores report part `0xd07`. (Marketing calls this "octa-core" — the A53 cluster is not surfaced.)
- **Max clock 1.734 GHz** per core (`cpufreq/cpuinfo_max_freq = 1734000` kHz, read under `adb root`).
- Features: `fp asimd aes pmull sha1 sha2 crc32`. ABI `arm64-v8a` (+ `armeabi-v7a`). 4 KB pages.

### GPU
- **Renderer** (`dumpsys SurfaceFlinger`): **NVIDIA Corporation / NVIDIA Tegra**, **OpenGL ES 3.2**, driver **NVIDIA 495.00**, **EGL 1.5**. Full `GL_NV_*` extension set present.
- Architecture **_(spec)_**: Maxwell **GM20B**, 256 CUDA cores.

### Memory
- **`MemTotal` = 3,009,644 kB (~2.87 GiB)** (`/proc/meminfo`).
- **`SwapTotal` = 902,888 kB (~882 MiB)** — `zram0` compressed-RAM swap.

### Storage
- Physical disk **`sda` ~465.8 GiB (~500 GB)** — the Pro's drive (`foster_e_hdd`), on the SATA controller (`androidboot.boot_devices=…tegra-sata.0…`). GPT, ~32 partitions.
- Key **ext4** mounts (`df -h`, `/proc/mounts`):

  | Mount | Device | Size | Notes |
  |---|---|---|---|
  | `/data` | `sda32` | **447 GB (~444 GB free, 1% used)** | container images + workspaces; `rw,noatime,nobarrier` |
  | `/` | `sda22` | 1.9 GB | system, mounted **ro** |
  | `/vendor` | `sda24` | 758 MB | |
  | `/cache` | `sda23` | 232 MB | |

### Display
- **Physical 3840 × 2160 (4K)**; current render **override 1920 × 1080**; density **320 dpi** (`wm size` / `wm density`).

### Network
- **`eth0` — Gigabit Ethernet, the live link:** MAC `00:04:4b:xx:xx:xx` (NVIDIA OUI; suffix redacted), IPv4 **`10.0.0.88/24`**, plus global and link-local IPv6 (redacted). This is the box's stable address used everywhere below.
- **`wlan0` — present but `DOWN`.** The box runs on wired Ethernet.

### Thermals & load (idle snapshot)
`/sys/class/thermal`: CPU **33 °C**, GPU **31 °C**, PLL 32 °C, board 36 °C, diode 37.75 °C, PMIC 50 °C. Load average around **0.03 / 0.02 / 0.00** at idle.

</details>

<a id="os"></a>

## 🐧 Operating system

![LineageOS](https://img.shields.io/badge/build-22.2--20260608--NIGHTLY--foster-1e8e3e?style=flat-square)
![type](https://img.shields.io/badge/type-userdebug-orange?style=flat-square)
![root](https://img.shields.io/badge/root-adb_root_(no_Magisk)-critical?style=flat-square)

- **LineageOS 22.2** — `22.2-20260608-NIGHTLY-foster`; **Android 15** (SDK **35**), security patch **2026-06-01**.
- Build `lineage_foster-userdebug 15 BP1A.250505.005`, type **`userdebug`**, so `adb root` gives a real root shell on-device (`uid=0`, SELinux `u:r:su:s0`); **no Magisk, no on-device `su`**.
- This is an **unofficial** build. foster's official LineageOS support ended at roughly LOS 18.1 / Android 11, so 22.2 is community/self-built: `ro.build.type=userdebug` + `ro.build.tags=release-keys`, built by `ro.build.user=root` on `ro.build.host=ea7fe48de6dd` (a 12-hex Docker container ID, the signature of a containerized ROM build).
- **Kernel `4.9.141`** (`4.9.141-g9d1bd583388e`, SMP PREEMPT, `aarch64`, **Toybox** userland), built 2026-06-08.
- **Vendor base:** stock NVIDIA **Android 11** blobs (`…/foster:11/RQ1A.210105.003`); Lineage 22.2 (Android 15) runs on top of the Android-11 vendor image.
- **ADB over network is persistent** on `:5555` (`persist.adb.tcp.port=5555`), so the box is reachable at `10.0.0.88:5555` across reboots, hands-off.

> [!WARNING]
> **Do not accept an OTA / update to a stock "user" build.** This is a self-built **userdebug** LineageOS image; a stock update would overwrite it and take `adb root` (and the Docker setup that depends on it) with it. Full flash/rebuild reference: [`docs/01-rooting-and-lineageos.md`](docs/01-rooting-and-lineageos.md).

> [!IMPORTANT]
> The **4.9 kernel is the defining constraint** of this box: it forces Docker onto **cgroup v1**, and its **bridge/veth path is broken** (ARP stays `INCOMPLETE` across `docker0`) — so **every container runs `--network host`**. Details: [`docs/02-docker-on-kernel-4.9.md`](docs/02-docker-on-kernel-4.9.md).

<a id="stack"></a>

## 🧱 The stack

```mermaid
flowchart TB
    LAN(["🏠 Home LAN — 10.0.0.88 (no port-forwards)"])
    subgraph SHIELD["🛡️ NVIDIA SHIELD TV Pro · foster · Tegra X1 · 3 GB RAM"]
        K["🐧 Linux 4.9.141 · LineageOS 22.2 / Android 15 (userdebug)"]
        DK["🐳 dockerd 24.0.9 · cgroup v1 · overlay2 · --network host"]
        K --> DK
        DK --> CO["📦 your containers"]
    end
    LAN <--> SHIELD
```

- **🐳 Docker 24.0.9** (static arm64) — on **cgroup v1** (forced via a private-mount-namespace), **overlay2** on ext4 `/data`, **`--network host`** (the Tegra X1 kernel's bridge/veth path is broken — ARP stays INCOMPLETE across `docker0`). Reboot-persistent via an Android `init` service.

> [!NOTE]
> **Retired in December 2026:** the dashboard (`shield-c2`), the Claude terminal (`claude-term`), Uptime-Kuma and the automatic deploy from GitHub. Their code was removed from this repository. The git history keeps it, for example `git show a7dc5ca:shield-c2/README.md`. Old versions get no security updates, so check their packages before you use them.

<a id="security"></a>

## 🔒 Dependencies & security notes

- **No packages to track:** the repository holds scripts and documents only, with no `package.json` or lock file.
- **Containers share the host's network,** so every port a container opens is open on the LAN. Keep the box off the internet (no port-forwards) and give each service its own sign-in.
- The static Docker binaries are **not committed** (large; `.gitignore`d).

## 🗂️ What's in this repo

| Path | What |
|---|---|
| 📄 [`docs/01-rooting-and-lineageos.md`](docs/01-rooting-and-lineageos.md) | The current rooted / LineageOS 22.2 state and how to reproduce it. |
| 🐳 [`docs/02-docker-on-kernel-4.9.md`](docs/02-docker-on-kernel-4.9.md) | The Docker-on-kernel-4.9 configuration that runs on the box. |
| 🔑 [`docs/shield-ssh.md`](docs/shield-ssh.md) | Key-only SSH to and from the box. |
| 🔧 [`docker-bringup/`](docker-bringup/) | The on-device scripts: the `dockerd` init service, the SSH server and persistent ADB. |
| 🛠️ [`tools/`](tools/) | Host-side tools: the app-sideload updater and the repository bundles. |

<div align="center">
<sub>Hardware/OS figures read live over ADB from a single device. Your mileage on other foster units will vary.</sub>
</div>
