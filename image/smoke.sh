#!/bin/bash
# Run inside the converted VM through incus exec.
set -euo pipefail
for unit in incus-agent systemd-networkd systemd-resolved; do
    systemctl is-active --quiet "$unit"
done
if systemctl is-active --quiet ssh.socket ssh.service websocat.service docker.service; then
    echo 'Unexpected active guest service' >&2
    exit 1
fi
test -z "$(ss -H -lntu 'sport = :5355')"
# shellcheck disable=SC2016
systemd-run --quiet --wait --pipe --collect --uid=user --working-directory=/home/user \
    -p EnvironmentFile=/etc/amp-orb.env bash -euc '
    test "$(id -u)" = 1000
    test "$(sudo -n id -u)" = 0
    test "$(command -v git)" = /opt/git/bin/git
    amp --version
    git --version
    node --version
    nix --version
    tmux -V
    docker --version
    curl -fsS --max-time 15 https://ampcode.com/ -o /dev/null
    agent-browser open "data:text/html,<title>IncusPOC</title>"
    test "$(agent-browser get title)" = IncusPOC
    agent-browser close
    '
