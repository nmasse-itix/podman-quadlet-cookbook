# Podman Quadlet: Automatic Ripping Machine

## Overview

[Automatic Ripping Machine](https://github.com/automatic-ripping-machine/automatic-ripping-machine)
(ARM) rips an optical disc as soon as it is inserted: MakeMKV for Blu-ray and DVD, HandBrake for
the transcode, abcde for audio CD. This cookbook runs it as a Podman Quadlet.

This cookbook:

- Runs the upstream image `docker.io/automaticrippingmachine/automatic-ripping-machine`, pinned to
  the version `ARM_VERSION` of `/etc/quadlets/arm/config.env` (`2.25.0`). The manifest is
  multi-architecture (amd64, arm64 and arm/v7).
- Runs the container **privileged**, with host networking, as the upstream documentation requires.
- Stores the database, the logs, the configuration and the rips as **persistent data** under
  `/var/lib/quadlets/arm`. Nothing in it is precious: a completed rip is meant to be moved out of
  `media/completed`.
- Seeds `arm.yaml` and `apprise.yaml` on first boot, owned by the user of ARM, then never touches
  them again.
- Loads the `sg` kernel module, without which MakeMKV does not see the drives.

It does not provide a reverse proxy, nor anything that moves the completed rips elsewhere.

## Prerequisites

- Podman 5.6.0 or later, for the `Policy=` key of `arm.image`. Fedora CoreOS 45 ships podman 6.2.1;
  the quadlet generator of podman 5.4.1 rejects the unit with `unsupported key 'Policy'`.
- The `base` cookbook (implicit dependency).
- One or more optical drives, seen by the system as `/dev/srN` and `/dev/sgN`. In a VM, pass the
  SATA or USB controller of the drive through to the VM: MakeMKV needs to send its own SCSI
  commands to the drive.
- Disk space under `/var` for the rips: a Blu-ray rip is several tens of gigabytes, and the raw rip
  and its transcode both exist until the transcode ends.
- CPU for the transcode: HandBrake encodes on the CPU unless a GPU is passed to the container,
  which this cookbook does not do.
- Network access at the first boot, to pull the image (about 2 GB).

## Why privileged

ARM was written for Docker running as root, and its container does several things a confined
container cannot do:

- it runs its own `systemd-udevd`, whose rule `51-docker-arm.rules` starts a rip on the `change`
  event of a `sr[0-9]` device;
- it mounts the disc read-only on `/mnt/dev/srN`, to identify it;
- MakeMKV sends raw SCSI commands to `/dev/sgN`.

`--privileged` gives the container every device of the host, write access to `/sys`, the
capability to mount, and it disables the SELinux label separation of this container. Run this
cookbook on a machine dedicated to ripping.

Host networking guarantees that the `systemd-udevd` of the container receives the uevents the
kernel sends on its netlink socket. It also exposes the web interface on port 8080 of the host.

The `arm` user of the container is a member of the group with GID 11, the `cdrom` group of Fedora,
since arm-dependencies 1.7.3. The image of ARM 2.25.0, the latest release on 2026-12-31, is built
on arm-dependencies 1.8.0.

## Files

| Path | Content |
|------|---------|
| `/etc/quadlets/arm/config.env` | `ARM_VERSION`, the tag of the image. Shipped by the cookbook; an operator may replace it. |
| `/etc/quadlets/arm/arm.yaml` | Seed of the configuration file. Shipped by the cookbook; an operator may replace it before the first boot. |
| `/etc/quadlets/arm/apprise.yaml` | Seed of the notification settings, shipped by the cookbook. |
| `/etc/quadlets/arm/init.sh` | Copies the seeds that ARM does not have yet. |
| `/etc/modules-load.d/arm.conf` | Loads the `sg` module at boot. |
| `/var/lib/quadlets/arm/config/` | Mounted on `/etc/arm/config`: `arm.yaml`, `apprise.yaml`, `abcde.conf`. ARM creates `abcde.conf` itself. |
| `/var/lib/quadlets/arm/home/` | Mounted on `/home/arm`: `db/` (SQLite), `logs/`, `media/raw`, `media/transcode`, `media/completed`, `music/`, `.MakeMKV/`. |

Once a file exists under `config/`, its seed is never read again: changing
`/etc/quadlets/arm/arm.yaml` has no effect on a running installation. The web interface writes the
settings back to `config/arm.yaml`.

## The seeds

The seeds are `setup/arm.yaml` and `setup/apprise.yaml` of ARM 2.25.0, with one change:
`WEBSERVER_IP: 0.0.0.0` instead of `x.x.x.x`. With `x.x.x.x`, ARM binds its web interface to the
first IPv4 address that is not `127.0.0.1`, and the health check could not reach it on the loopback.

The cookbook seeds them itself because the container would otherwise copy its defaults as root.
The web interface, which runs as the `arm` user, could then read the settings but not save them.

A new version of ARM may add keys to its `setup/arm.yaml`. They do not reach an existing
`config/arm.yaml`: compare the two after an upgrade.

## MakeMKV key

With `MAKEMKV_PERMA_KEY: ""` in `arm.yaml`, ARM fetches the current beta key of MakeMKV at each rip.
A purchased key goes in `MAKEMKV_PERMA_KEY`.

## Ports

| Port | Bound to | Use |
|------|----------|-----|
| `8080/tcp` | all (`WEBSERVER_IP: 0.0.0.0`) | Web interface. The list of the jobs is public; the settings, the database and the actions on a job need a login |

## First login

ARM creates an `admin` user with the password `password` when its database is created (`arm/ui/utils.py`
in ARM 2.25.0). Change it at once, from the *Change password* page of the web interface: the port
listens on every address of the host.

## UID and GID

| Name | ID | Use |
|------|----|-----|
| `arm` | 10037 | Owner of `/var/lib/quadlets/arm`, and the user the container renumbers its own `arm` user to (`ARM_UID`) |
| `itix-svc` | 10000 | Group of the same files (`ARM_GID`) |

The container starts as root (phusion baseimage, runit) and runs the web interface and the rippers
as its `arm` user.

## Upgrades

The version is `ARM_VERSION` in `/etc/quadlets/arm/config.env`, read by `arm.image` and
`arm.container`. There is no auto-update: an upgrade is a change of that file, then a restart of
`arm.target`. Upstream publishes each version as a tag of the same name, and rebuilds the tag of the
current version every night from its `main` branch.

`arm.image` pulls with `Policy=missing`: podman pulls the tag only when it is not in local storage.
A restart therefore keeps the image already pulled, and a nightly rebuild of the same tag does not
replace it. A new `ARM_VERSION` is pulled at the next start of `arm.target`. To take a rebuild of
the same tag, remove the image with `podman rmi`, then restart `arm.target`.

A new version of ARM may upgrade its SQLite database with an Alembic migration: the web interface
then shows a database update page. Going back to an older version means restoring
`/var/lib/quadlets/arm/home/db` from a copy taken before the upgrade.

A new version may also add keys to its `setup/arm.yaml`, which do not reach an existing
`config/arm.yaml` (see *The seeds*).

## Usage

```sh
sudo systemctl start arm.target
sudo systemctl status arm.service
sudo podman logs -f arm
sudo tail -f /var/lib/quadlets/arm/home/logs/arm.log
curl -sS -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8080/
```

To check that the drives are seen, from inside the container (the image has no `lsscsi`):

```sh
sudo podman exec arm sh -c 'ls -l /dev/sr* /dev/sg*'
sudo podman exec -u arm arm makemkvcon -r info disc:9999
```
