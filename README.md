# amp-incus

Run [self-hosted Amp orbs](https://ampcode.com/docs/orbs/self-hosted) as unprivileged Incus OCI containers. Each thread has its own filesystem and nested Docker daemon. The provider never starts Docker on the host or launches VMs.

## Incus prerequisites

The dispatcher targets `--project amp-orbs` explicitly. Keep profiles and images private to that project. Use a dedicated managed NAT bridge with port isolation, address filtering and private network restrictions. Incus manages bridge networks and their ACLs in `default` even when their consumers are in another project.

Configure `amp-base` with a root disk, a NIC on the dedicated bridge, `boot.autostart=false`, `security.privileged=false`, `security.nesting=true` and `oci.entrypoint=/usr/bin/sleep infinity`. Create three more profiles with the following limits:

| Profile | limits.cpu | limits.memory |
| --- | ---: | ---: |
| tiny | 1 | 2GiB |
| small (fallback) | 2 | 4GiB |
| medium | 4 | 8GiB |

Import once. Incus tracks the upstream alias for new orbs. Existing containers retain their files and installed tools when paused, but running processes stop. Project snapshots are not used.

```sh
incus --project amp-orbs remote add amp-registry https://us-central1-docker.pkg.dev --protocol=oci
incus --project amp-orbs image copy amp-registry:amp-prod-0/amp-orb/amp-orb:latest local: \
  --target-project amp-orbs --alias amp-orb --auto-update
```

## Personal provider

Register the provider once on the controller host. If Amp has already registered it here, skip registration. Add the three profile names verbatim in Settings → Orbs and select `small` as the default size. Keep public portals off. Use a trusted account with Incus access and a lingering systemd user manager.

```sh
install -Dm755 dispatch.sh ~/.local/lib/amp-incus/dispatch.sh
install -Dm644 amp-orb-provider.service ~/.config/systemd/user/amp-orb-provider.service
systemctl --user daemon-reload
systemctl --user enable --now amp-orb-provider.service
incus --project amp-orbs list
journalctl --user -u amp-orb-provider.service -n 30
```

The controller uses the Amp CLI's stored provider credential. Never put it in a profile or a guest. To test the full integration, start a thread on this provider, write a file in the guest, archive and resume the thread, verify the file survived, then delete the test thread and check the instance disappeared.

## Earlier standalone VM image experiment

The instructions below are independent of the OCI provider. Skip them for self-hosted orbs.

On an amd64 Linux host with Bash, Incus VM support and `qemu-img`, run:

```sh
./build-image amp-orb-v1
```

Use a new alias for each build. The script targets the current Incus remote and project. It expects a default profile with a `root` disk and a managed network with IPv4 DHCP, DNS and internet access. To select a different network, run `INCUS_NETWORK=buildbr0 ./build-image amp-orb-v2`.

The builder uses 4 vCPUs, 8 GiB RAM and a 32 GiB disk. It downloads the pinned amd64 OCI manifest in [image/build.sh](image/build.sh), unpacks the layers with umoci, installs Debian's kernel and bootloader, and uses distrobuilder to package a 16 GiB QCOW2 disk. Debian packages come from the current repositories, so rebuilds can differ. Allow about 2 GiB of temporary host space for the compressed export in addition to Incus storage.

The script checks the disk, imports it with a temporary alias and boots a separate 2 vCPU, 4 GiB VM. [The smoke test](image/smoke.sh) checks guest services, sudo, Amp, development tools, HTTPS and a headless browser. Only a passing image receives the requested alias. The script removes its temporary guests and exports on exit and discards a failed candidate.

## Run a guest

```sh
incus launch amp-orb-v1 amp-test --vm -n incusbr0 \
  -c limits.cpu=2 -c limits.memory=4GiB -c boot.autostart=false \
  -c migration.stateful=true -d root,size=16GiB -d root,size.state=5GiB
# Once the agent and network are ready:
incus exec amp-test -- bash -s <image/smoke.sh
incus stop amp-test --stateful
incus start amp-test
incus delete -f amp-test
```

The guest's `user` account has passwordless sudo. Use an isolated network for untrusted workloads. SSH, the WebSocket SSH proxy, Docker and LLMNR are off by default. To run Amp, start a guest systemd unit as `user` in `/home/user` with `EnvironmentFile=/etc/amp-orb.env` to restore the OCI environment.

Fresh guests generate distinct machine IDs. Cloning a running system's disk snapshot also copies its machine ID and thread data. Use the base image for new guests until you have a process to remove that state from reusable snapshots.
