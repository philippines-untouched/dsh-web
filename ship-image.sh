#!/usr/bin/env bash
# Build the dsh image on this Mac and ship it to the VM via scp + docker load.
#
# Usage (run from deploy/dsh on your Mac):
#   ./ship-image.sh user@vm                  # build native arch + ship
#   PLATFORM=linux/amd64 ./ship-image.sh user@vm   # cross-build for an x86 VM
#   REMOTE_DIR=/home/user/dsh ./ship-image.sh user@vm   # different VM path
#
# ARCH MATTERS: this Mac and the target OCI VM are both arm64, so the plain
# invocation is correct. If you ever deploy to an x86_64 host instead, the
# image must be cross-built with PLATFORM=linux/amd64 (Docker Desktop
# emulates the build). `docker load` won't catch a mismatch — the container
# fails at run time with "exec format error". The script prints the built
# image's arch; verify it matches `uname -m` on the host.

set -euo pipefail

VM_HOST="${1:?usage: $0 <user@vm-host>}"
IMAGE_TAG="${IMAGE_TAG:-dsh-web:local}"
PLATFORM="${PLATFORM:-}"
REMOTE_DIR="${REMOTE_DIR:-/srv/dsh}"
TARBALL="dsh-web.tar"

cd "$(dirname "$0")"

if [[ -n "$PLATFORM" ]]; then
  echo "==> Building ${IMAGE_TAG} for ${PLATFORM}"
  docker build --platform "$PLATFORM" -t "$IMAGE_TAG" .
else
  echo "==> Building ${IMAGE_TAG} (native arch)"
  docker build -t "$IMAGE_TAG" .
fi

ARCH="$(docker image inspect --format '{{.Architecture}}/{{.Os}}' "$IMAGE_TAG")"
echo "==> Image arch: ${ARCH}  (VM must match: run 'uname -m' on the VM)"

echo "==> Saving to ${TARBALL}"
docker save -o "$TARBALL" "$IMAGE_TAG"

echo "==> Copying to ${VM_HOST}:${REMOTE_DIR}/"
scp -C "$TARBALL" "${VM_HOST}:${REMOTE_DIR}/"

echo "==> Loading on the VM"
ssh "${VM_HOST}" "docker load -i ${REMOTE_DIR}/${TARBALL} && rm -f ${REMOTE_DIR}/${TARBALL}"

echo "==> Done. On the VM, run (no --build — the image is already present):"
echo "    docker compose up -d"
