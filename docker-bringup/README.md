# `docker-bringup/`: the on-device scripts

The scripts that start Docker and SSH on this Shield. They run on the device (Toybox `/system/bin/sh`). See [`../docs/02-docker-on-kernel-4.9.md`](../docs/02-docker-on-kernel-4.9.md) for the configuration they implement and [`../docs/shield-ssh.md`](../docs/shield-ssh.md) for SSH.

| File | Role |
|---|---|
| `dockerd.rc` | Android `init` service that runs `dockerd-svc.sh` after boot. |
| `dockerd-svc.sh` | Prepares the environment, starts SSH, then runs dockerd in a private mount namespace with cgroup v1. |
| `resolv.conf` | Name servers for `docker pull`; Android has no such file. |
| `dropbear.sh`, `dropbear-build.sh` | The static SSH server: start it, and build it. |
| `adb-persist.sh` | Keeps ADB over the network on after a restart (`persist.adb.tcp.port=5555`). |

The launchers of the retired services and the network diagnostics were removed. They are in the git history: `git show a7dc5ca:docker-bringup/README.md` lists them.

> The static Docker binaries (`docker-bringup/docker/`, `bin/busybox`) are **not committed** (large; `.gitignore`d). Fetch Docker 24.0.9 from `download.docker.com/linux/static/stable/aarch64/docker-24.0.9.tgz`.
