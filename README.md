# amp-incus

Run [self-hosted Amp orbs](https://ampcode.com/docs/orbs/self-hosted) as unprivileged Incus containers. Each thread gets its own filesystem and Docker daemon. The host runs no Docker daemon.

Pausing stops the container. Resuming keeps files and installed tools, but restarts Docker and Amp. Deleting the orb removes its disk.

## Prepare Incus

Use an x86_64 Linux host with Incus, Bash, `flock`, systemd and the Amp CLI at `~/.local/bin/amp`. Run these commands as a trusted user with Incus access and an Amp login.

First, provide a dedicated NAT bridge named `ampbr0` in the `default` project. Restrict access to the host and private networks with [Incus network ACLs](https://linuxcontainers.org/incus/docs/main/howto/network_acls/). Containers share the host kernel.

Set `pool` to your storage pool name and run this block once:

```sh
pool=default
incus --project default project create amp-orbs -c features.networks=false
inc() { incus --project amp-orbs "$@"; }
inc profile create amp-base
inc profile set amp-base boot.autostart=false security.privileged=false \
  security.nesting=true 'oci.entrypoint=/usr/bin/sleep infinity'
inc profile device add amp-base root disk path=/ pool="$pool" size=20GiB
inc profile device add amp-base eth0 nic name=eth0 network=ampbr0 \
  security.port_isolation=true security.mac_filtering=true \
  security.ipv4_filtering=true security.ipv6_filtering=true

size() { inc profile create "$1" && inc profile set "$1" limits.cpu="$2" limits.memory="$3"; }
size tiny 1 2GiB
size small 2 4GiB
size medium 4 8GiB

inc remote add amp-registry https://us-central1-docker.pkg.dev --protocol=oci
inc image copy amp-registry:amp-prod-0/amp-orb/amp-orb:latest local: \
  --target-project amp-orbs --alias amp-orb --auto-update
```

Incus refreshes `amp-orb` for new threads. Existing orbs keep their original filesystem.

## Connect Amp

Run `amp orb provider create amp-incus` once unless this host already has a registered provider. In **Settings → Orbs**, add `tiny`, `small` and `medium`, choose `small` as the default and leave public portals off.

From the repository root:

```sh
loginctl enable-linger "$USER"
install -Dm755 dispatch.sh ~/.local/lib/amp-incus/dispatch.sh
install -Dm644 amp-orb-provider.service ~/.config/systemd/user/amp-orb-provider.service
systemctl --user daemon-reload
systemctl --user enable --now amp-orb-provider.service
```

Start a thread on the provider and check `incus --project amp-orbs list`. If it doesn't connect, run `journalctl --user -u amp-orb-provider.service -n 30`.
