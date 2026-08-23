# DeepSeek Harness container image.
#
# There is no official published image yet (the upstream repo ships no
# Dockerfile), so this image installs the dsh launcher from npm. The web and
# headless profiles auto-initialize on first use under $DSH_HOME.
#
# Build once:   docker compose build        (or: docker compose up -d --build)
# Push/pull:    docker tag dsh-web:local ghcr.io/<you>/dsh-web:<tag>
#               docker push ghcr.io/<you>/dsh-web:<tag>
#               DSH_IMAGE=ghcr.io/<you>/dsh-web:<tag> docker compose up -d

FROM node:24-bookworm-slim

# Tools the agent will actually invoke inside the container.
RUN apt-get update && apt-get install -y --no-install-recommends \
      git \
      ca-certificates \
 && rm -rf /var/lib/apt/lists/*

# Pin the launcher version (dist-tag `latest` is a release candidate).
ARG DSH_VERSION=0.1.1-rc.2
RUN npm install -g @deepseek-ai/dsh@${DSH_VERSION}

# DSH_HOME holds ALL durable state: profiles, session history (JSONL),
# credentials (.credentials.yaml), settings, logs. Mount a volume here.
ENV DSH_HOME=/dsh-home

# The invoking directory is the workspace root — bind-mount your folder here.
WORKDIR /workspace

# Informational; with `network_mode: host` in compose this is not used for
# port publishing (the app binds 127.0.0.1 inside the shared host netns).
EXPOSE 3080

# Browser UI on the VM's loopback; --no-open because there is no browser here.
CMD ["dsh", "web", "--no-open"]
