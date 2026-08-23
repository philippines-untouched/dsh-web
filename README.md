# DeepSeek Harness on a headless VM — browser UI via SSH tunnel

Runs the DeepSeek Harness Web UI in Docker on your VM, loopback-only, and
reaches it from your Mac through an SSH local forward. No browser and no
exposed ports on the VM.

```
┌──────────────┐   ssh -L 3080:127.0.0.1:3080   ┌───────────────────────────────┐
│  your Mac    │ ──────────────────────────────▶ │  VM  (Docker, network_mode:  │
│  browser     │  encrypted tunnel              │  host — dsh binds 127.0.0.1  │
│ localhost:3080│                               │  :3080 on the VM loopback)    │
└──────────────┘                                └───────────────────────────────┘
```

## Why this shape

- `dsh web` binds `127.0.0.1:3080` and **rejects `--host 0.0.0.0` on purpose**
  (it would expose remote code execution to the network). Loopback + tunnel is
  the intended deployment posture.
- The `/api` browser-trust fence accepts `localhost` as loopback, so requests
  arriving through the tunnel pass without extra flags.
- **No official image exists yet** (the upstream repo ships no Dockerfile), so
  the image is built from `node:24` + npm — on your Mac — and shipped to the
  VM with `ship-image.sh` (or built there; see below).
- `network_mode: host` is required: docker port publishing (`-p`) connects to
  the container's eth0, but dsh listens on loopback — it would be
  connection-refused.

## VM setup (one time)

1. Copy this folder to the VM and configure it:

   ```bash
   scp -r deploy/dsh user@vm:/srv/dsh
   ssh user@vm
   cd /srv/dsh
   cp .env.example .env
   $EDITOR .env     # set DSH_WORKSPACE, DEEPSEEK_API_KEY
   mkdir -p "$DSH_WORKSPACE"
   ```

2. Get the image onto the VM — **build on your Mac and scp it** (no npm/build
   on the VM). The VM is an **OCI ARM instance (arm64)**, same as this Mac, so
   the native build is correct:

   ```bash
   # on your Mac, from deploy/dsh:
   ./ship-image.sh user@vm
   ```

   The script builds `dsh-web:local`, `docker save`s it, `scp`s it, and runs
   `docker load` on the VM. Manual equivalent:

   ```bash
   docker build -t dsh-web:local .
   docker save -o dsh-web.tar dsh-web:local
   scp -C dsh-web.tar user@vm:/srv/dsh/
   ssh user@vm "docker load -i /srv/dsh/dsh-web.tar && rm /srv/dsh/dsh-web.tar"
   ```

   **Arch matters:** an arm64 image fails on an x86_64 host at run time with
   `exec format error` — `docker load` won't catch it. Mac and OCI VM are both
   arm64 here, so no `--platform` flag is needed. If you ever deploy to an
   x86_64 host instead, cross-build with
   `PLATFORM=linux/amd64 ./ship-image.sh <host>` and confirm the printed arch.

   **Alternative: build on the VM** (needs outbound npm access there):

   ```bash
   docker compose up -d --build
   ```

3. Start and check:

   ```bash
   docker compose up -d        # no --build: the image is already present
   docker compose logs -f      # wait for "serving ... 127.0.0.1:3080"
   docker compose ps           # expect: Up (healthy)
   ```

4. (Optional) smoke test on the VM itself:

   ```bash
   curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:3080/
   ```

## Mac setup (every session)

```bash
cd deploy/dsh
./tunnel.sh user@vm            # or ./tunnel.sh user@vm 8080 for another local port
# open http://localhost:3080 in your browser
```

Ctrl+C closes the tunnel. First visit: create a session in the Web UI; if you
left `DEEPSEEK_API_KEY` empty, paste a key under **Settings -> Models**.

## One-shot tasks (no browser)

The same image can run the official headless mode — a fresh persisted session
that prints the final answer and exits:

```bash
docker compose run --rm dsh --profile headless "fix the failing test"
```

Sessions are persisted in the `dsh_home` volume, so history survives restarts
(`docker compose down` keeps the volume; `docker compose down -v` deletes it).

## Pull-based deploys (optional)

```bash
docker tag dsh-web:local ghcr.io/<you>/dsh-web:0.1.1-rc.2
docker push ghcr.io/<you>/dsh-web:0.1.1-rc.2
# on the VM: set DSH_IMAGE=ghcr.io/<you>/dsh-web:0.1.1-rc.2 in .env
docker compose pull && docker compose up -d
```

## Notes & gotchas

- **Sandbox backend inside Docker:** bash confinement on Linux uses bubblewrap
  (else Landlock), both of which need kernel/privilege support in containers.
  This setup sets `DSH_PERMISSION_MODE=danger-full-access` — the container is
  the isolation boundary. Without it, agent bash calls fail closed with
  `SANDBOX_UNAVAILABLE` rather than running unconfined.
- **`init: true`** runs tini as PID 1 so `docker compose stop` / reboots shut
  dsh down gracefully (it drains ~5s on SIGTERM).
- **Security:** the only route to the Web UI is the SSH tunnel; the VM exposes
  nothing on its network interfaces. Do not bind to a LAN IP or add
  `--trusted-host` entries to "fix" remote access — that defeats the 0.0.0.0
  guardrail. The API is an RCE-capable agent bridge, not an auth layer.
- **Updates:** bump `DSH_VERSION` in `.env`, rebuild, and re-ship:
  `./ship-image.sh user@vm && ssh user@vm "cd /srv/dsh && docker compose up -d"`
- `DEEPSEEK_API_KEY` may also live in `$DSH_HOME/.credentials.yaml` inside the
  `dsh_home` volume — the harness reads env first, then that file, then `.env`
  files in the workspace.
