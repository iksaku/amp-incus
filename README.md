# amp-incus

Build a private Incus VM image from [Amp's official orb image](https://ampcode.com/docs/orbs/self-hosted#docker-image). The builder runs inside a disposable Debian VM. Docker Engine is not required on the host.

This repository builds and tests the image only. It doesn't register an Amp provider or start threads.

## Build and verify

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
