#!/bin/bash
# Executed inside the unpacked Amp root filesystem.
set -euo pipefail
systemd-detect-virt --chroot || { echo 'Refusing to prepare a live system' >&2; exit 1; }
export DEBIAN_FRONTEND=noninteractive
apt-get update -o Dir::Etc::sourcelist=sources.list.d/debian.sources -o Dir::Etc::sourceparts=-
apt-get install -y --no-install-recommends \
    systemd-sysv systemd-resolved udev dbus kmod iproute2 initramfs-tools \
    linux-image-amd64 grub-efi-amd64 grub-efi-amd64-signed shim-signed

rm -rf /var/lib/apt/lists/* /etc/ssh/ssh_host_*
rm -f /usr/sbin/policy-rc.d /var/lib/dbus/machine-id
truncate -s 0 /etc/machine-id
passwd -l user
systemctl disable ssh.service ssh.socket websocat.service

systemctl enable systemd-networkd systemd-resolved
mkdir -p /etc/systemd/resolved.conf.d
printf '[Resolve]\nLLMNR=no\n' >/etc/systemd/resolved.conf.d/amp.conf
ln -sf /run/systemd/resolve/stub-resolv.conf /etc/resolv.conf
cat >/etc/systemd/network/10-guest.network <<'NETWORK'
[Match]
Name=en* eth*
[Network]
DHCP=yes
[DHCPv4]
ClientIdentifier=mac
NETWORK
