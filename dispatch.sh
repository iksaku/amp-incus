#!/bin/bash
set -euo pipefail

orb=${ORB_ID:?}
[[ $orb =~ ^amp-[a-zA-Z0-9-]+$ ]] || { echo 'Invalid orb ID' >&2; exit 1; }
inc() { incus --project amp-orbs "$@"; }

# Serialize retries for this orb without blocking other threads.
exec 9>"${XDG_RUNTIME_DIR:?}/$orb.lock"
flock -w 90 9
state=$(inc list "^$orb$" -c s -f csv)
case ${ORB_OPERATION:?} in
    pause)
        if [[ $state == RUNNING ]]; then
            # The unprivileged OCI init cannot terminate the root-owned daemon.
            inc exec "$orb" -- bash -ec '
                if pkill -TERM -x dockerd; then
                    timeout 20 bash -c "while pgrep -x dockerd >/dev/null; do sleep 0.2; done"
                fi
            ' || echo 'Docker did not shut down cleanly' >&2
            inc stop "$orb" --timeout 10 || inc stop "$orb" --force
        fi
        exit 0 ;;
    delete)
        if [[ -n $state ]]; then inc delete -f "$orb"; fi
        exit 0 ;;
    spawn) ;;
    *) echo 'Unknown orb operation' >&2; exit 1 ;;
esac

size=${ORB_TYPE:-small}
case $size in
    tiny|small|medium) ;;
    *) echo "Unknown orb size: $size" >&2; exit 1 ;;
esac
: "${ORB_TOKEN:?}"
if [[ -z $state ]]; then
    inc init amp-orb "$orb" -p amp-base -p "$size"
fi
if [[ $state != RUNNING ]]; then inc start "$orb"; fi

# OCI has no systemd. Keep the Docker daemon and its network inside the orb.
inc exec "$orb" --mode non-interactive -- bash -eu <<'DOCKER'
export HOME=/root
if ! docker info >/dev/null 2>&1; then
    echo '{}' >/run/amp-docker.json
    nohup setsid dockerd --config-file=/run/amp-docker.json --exec-opt native.cgroupdriver=cgroupfs \
        </dev/null >/var/log/amp-docker.log 2>&1 &
    timeout 30 bash -c 'until docker info >/dev/null 2>&1; do sleep 1; done' || {
        tail /var/log/amp-docker.log >&2
        exit 1
    }
fi
DOCKER

# Deliver the short-lived token over stdin, never in argv or instance config.
printf '%s\n' "$ORB_TOKEN" "${AMP_URL:-https://ampcode.com}" | inc exec "$orb" --mode non-interactive -- \
    setpriv --reuid=user --regid=user --init-groups env USER=user LOGNAME=user HOME=/home/user bash -euc '
    cd "$HOME"
    umask 077
    mkdir -p .cache/amp
    pidfile=.cache/amp/bootstrap.pid
    if [[ -s $pidfile ]]; then
        pid=$(cat "$pidfile")
        if [[ $pid =~ ^[0-9]+$ ]] && [[ $(ps -p "$pid" -o args=) == "amp orb bootstrap" ]]; then
            kill "$pid"
        fi
    fi
    IFS= read -r ORB_TOKEN
    IFS= read -r AMP_URL
    export ORB_TOKEN AMP_URL
    # Keep the log private, but let sudo git create a readable /etc/gitconfig.
    (umask 022; exec nohup setsid amp orb bootstrap) </dev/null >.cache/amp/bootstrap.log 2>&1 &
    echo $! >"$pidfile"
    '
