#!/usr/bin/env bash
# SSH tunnel from your Mac to the DeepSeek Harness Web UI on the VM.
#
# Run this on your Mac (you have SSH keys to the VM already). It forwards
# your local port to 127.0.0.1:<remote-port> ON the VM — the exact address
# dsh web binds (loopback only). Then open the browser URL it prints.
#
# Usage:
#   ./tunnel.sh user@vm-host                # local 3080 -> vm 127.0.0.1:3080
#   ./tunnel.sh user@vm-host 8080           # use local port 8080 instead
#   ./tunnel.sh user@vm-host 8080 3080      # explicit remote port
#
# Ctrl+C closes the tunnel. For a background tunnel add -f after ssh -N.

set -euo pipefail

VM_HOST="${1:?usage: $0 <user@vm-host> [local-port] [remote-port]}"
LOCAL_PORT="${2:-3080}"
REMOTE_PORT="${3:-3080}"

echo "Tunneling http://localhost:${LOCAL_PORT} -> ${VM_HOST}:127.0.0.1:${REMOTE_PORT}"
echo "Open http://localhost:${LOCAL_PORT} in your browser. Ctrl+C to close."

exec ssh -N \
  -o ExitOnForwardFailure=yes \
  -o ServerAliveInterval=60 \
  -o ServerAliveCountMax=3 \
  -L "${LOCAL_PORT}:127.0.0.1:${REMOTE_PORT}" \
  "${VM_HOST}"
