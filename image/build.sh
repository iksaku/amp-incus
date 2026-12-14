#!/bin/bash
# Run as root in a fresh, disposable Debian 13 amd64 Incus VM only.
set -euo pipefail
cd /root
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends \
    skopeo umoci distrobuilder qemu-utils gdisk dosfstools btrfs-progs rsync ca-certificates jq

image=us-central1-docker.pkg.dev/amp-prod-0/amp-orb/amp-orb
digest=sha256:ba36f5fe41d58c857f206173d1ad6876b1c2df7d684a0955524acc415ed9f80c
skopeo copy --retry-times 2 "docker://$image@$digest" oci:/root/oci:amp
umoci unpack --image /root/oci:amp /root/bundle

root=bundle/rootfs
jq -er '.process.env[]' bundle/config.json >"$root/etc/amp-orb.env"
cp -L /etc/resolv.conf "$root/etc/resolv.conf"
# Keep the chroot mounts private and release them before packaging the disk.
unshare --mount bash -e <<'MOUNTS'
cd bundle/rootfs
mount --rbind /dev dev
mount -t proc proc proc
mount --rbind /sys sys
chroot . /bin/bash < /root/prepare.sh
MOUNTS

mkdir -p out
distrobuilder pack-incus --vm incus.yaml bundle/rootfs out
