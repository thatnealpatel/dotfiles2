#!/usr/bin/env bash
# Run bootstrap end to end in a throwaway container.
#
#   .bootstrap/test/run.sh --no-tailscale              debian 13, all stages, then checks
#   .bootstrap/test/run.sh --no-tailscale --os ubuntu  ubuntu 24.04 instead
#   .bootstrap/test/run.sh --no-tailscale 50-neovim    named stages only
#   .bootstrap/test/run.sh --no-tailscale -i           drop into zsh after checks
#   .bootstrap/test/run.sh --auth-key tskey-auth-...   join with an ephemeral key
#
# The working tree of this clone (tracked and untracked, uncommitted included)
# is snapshotted into a throwaway repo inside the container and bootstrap
# clones from that. Nothing in this clone is committed, pushed, or modified.
#
# ~/.cache, ~/s and ~/go in the container are named docker volumes, one set
# per distro, so the neovim build, the Go tip clone and build, and the module
# cache carry over between runs. Everything else is fresh each run. Reset with:
#   docker volume rm dotfiles2-test-{cache,s,go}-debian   (or -ubuntu)
set -euo pipefail

interactive=0
no_tailscale=0
auth_key=
os=debian
stages=()
while [ $# -gt 0 ]; do
  case $1 in
    --no-tailscale) no_tailscale=1; shift ;;
    -i)            interactive=1; shift ;;
    --os)          os=${2:?--os needs debian or ubuntu}; shift 2 ;;
    --os=*)        os=${1#*=}; shift ;;
    --auth-key)    auth_key=${2:?--auth-key needs a key}; shift 2 ;;
    --auth-key=*)  auth_key=${1#*=}; shift ;;
    -h|--help)     sed -n '2,17p' "$0"; exit 0 ;;
    -*)            echo "run.sh: unknown flag ${1%%=*}" >&2; exit 2 ;;
    *)             stages+=("$1"); shift ;;
  esac
done

if [ "$no_tailscale" = 1 ]; then
  [ -z "$auth_key" ] || { echo 'run.sh: --auth-key conflicts with --no-tailscale' >&2; exit 2; }
  tailscale=--no-tailscale
else
  [[ -n $auth_key && $auth_key != -* ]] || { echo 'run.sh: pass --auth-key KEY or --no-tailscale' >&2; exit 2; }
  tailscale=--auth-key=$auth_key
fi

case $os in
  debian) base=debian:13 ;;
  ubuntu) base=ubuntu:24.04 ;;
  *) echo "run.sh: --os must be debian or ubuntu" >&2; exit 2 ;;
esac

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
image="dotfiles2-test-$os"

docker build -q -t "$image" --build-arg "BASE=$base" "$here" >/dev/null

tty=()
[ -t 0 ] && tty=(-it)
if [ "$interactive" = 1 ] && [ ${#tty[@]} -eq 0 ]; then
  echo "run.sh: -i needs a terminal" >&2; exit 1
fi

docker run --rm "${tty[@]}" \
  -v "$root:/src:ro" \
  -v "dotfiles2-test-cache-$os:/home/neal/.cache" \
  -v "dotfiles2-test-s-$os:/home/neal/s" \
  -v "dotfiles2-test-go-$os:/home/neal/go" \
  -e BOOTSTRAP_NO_TAILSCALE="$no_tailscale" \
  -e SHELL_AFTER="$interactive" \
  "$image" bash /src/.bootstrap/test/inside.sh "$tailscale" ${stages[@]+"${stages[@]}"}
