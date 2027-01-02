# =============================================================================
# dev-container-supabase
#
# A standalone webdev workstation for local Supabase development, modeled on
# a project devcontainer and delivered as a `docker compose`
# service instead of a VS Code .devcontainer. It provides:
#   - Node.js 24 (via the Dev Containers base image) + Bun
#   - The Supabase CLI (for `supabase start` / local stack orchestration)
#   - Chromium + Playwright system dependencies (all three engines)
#   - Xvfb + x11vnc for headful browser debugging via VNC
#   - Git Credential Manager with an in-memory credential cache
#   - GitHub Copilot CLI (standalone binary)
#   - Docker CLI, paired with a `docker:dind` sidecar (see docker-compose.yml) so
#     the Supabase CLI can launch its local-stack service containers. DinD is
#     used — not DooD — because `supabase start` reaches its services at
#     127.0.0.1:*, which only works when the daemon shares this container's
#     network namespace (the same reason project devcontainers use Docker-in-Docker).
#   - Portable git-check / git-check-remote and xvfb-start / xvfb-stop helpers
#
# Version pins live here as ARGs; docker-compose.yml passes them through.
# =============================================================================

# --- Build-time version pins (single source of truth) -----------------------
# SUPABASE_VERSION is pinned to 3.4.0 by default; set it empty for "latest"
# from GitHub releases, or any release tag to match CI.
ARG NODE_MAJOR=24
ARG BUN_VERSION=1.4.5
ARG SUPABASE_VERSION=3.4.0
ARG GCM_VERSION=3.1.0
ARG GCP_VERSION=1.0.129
ARG GCM_CACHE_TIMEOUT=2592000
ARG CURL_OPTS="-fsSL --retry 5 --retry-delay 2 --retry-all-errors"

# =============================================================================
# Base image — same family a typical project devcontainer uses:
# Dev Containers TypeScript/Node image, Node ${NODE_MAJOR}, Debian bookworm.
# The default working user is `node`; its home is /home/node.
# =============================================================================
FROM mcr.microsoft.com/devcontainers/typescript-node:5-${NODE_MAJOR}-bookworm

ARG BUN_VERSION
ARG SUPABASE_VERSION
ARG GCM_VERSION
ARG GCP_VERSION
ARG GCM_CACHE_TIMEOUT
ARG CURL_OPTS
ARG USERNAME=node
ARG USER_HOME=/home/${USERNAME}

ENV DEBIAN_FRONTEND=noninteractive

# Puppeteer/Playwright: use the Playwright-managed browser rather than
# triggering Puppeteer's own Chromium download.
ENV PUPPETEER_SKIP_CHROMIUM_DOWNLOAD=true

# Make Bun available on PATH for every shell without needing /usr/local symlinks
# (the install lives under ${USER_HOME}/.bun, which is node-user private).
ENV PATH="${USER_HOME}/.bun/bin:${PATH}"

# =============================================================================
# System packages — single RUN to minimise layers:
#   - build prereqs + git/curl/ca-certificates/procps
#   - Xvfb + x11vnc for headful browser debugging
#   - Docker CLI (no daemon) — talks to the `docker:dind` sidecar over a shared
#     network namespace, so `supabase start` launches its service containers and
#     reaches them at 127.0.0.1:*.
# =============================================================================
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       git ca-certificates curl procps \
       software-properties-common \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* \
    \
    # --- Xvfb + x11vnc for headful browser debugging (headless runs are
    #     unaffected; only headed runs need xvfb-start first) ---
    && apt-get update \
    && apt-get install -y --no-install-recommends \
       xvfb \
       x11-utils \
       x11vnc \
    && mkdir -p /tmp/.X11-unix \
    && chmod 1777 /tmp/.X11-unix \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* \
    \
    # --- Docker CLI only (no daemon). It talks to the `docker:dind` sidecar
    #     over a shared network namespace (see compose), so `supabase start`
    #     can launch its service containers and reach them at 127.0.0.1:*. ---
    && install -m 0755 -d /etc/apt/keyrings \
    && curl ${CURL_OPTS} https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc \
    && chmod a+r /etc/apt/keyrings/docker.asc \
    && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian bookworm stable" \
       > /etc/apt/sources.list.d/docker.list \
    && apt-get update \
    && apt-get install -y --no-install-recommends \
       docker-ce-cli \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* \
    \
    # --- Git Credential Manager ---
    && ARCH=$(dpkg --print-architecture) \
    && curl ${CURL_OPTS} \
       "https://github.com/git-ecosystem/git-credential-manager/releases/download/v${GCM_VERSION}/gcm-linux-${ARCH}-${GCM_VERSION}.deb" \
       -o /tmp/gcm.deb \
    && apt-get install -y /tmp/gcm.deb \
    && rm /tmp/gcm.deb \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* \
    # Strip accumulated doc/man/info pages from all packages installed so far
    && rm -rf /usr/share/doc/* /usr/share/man/* /usr/share/info/*

# Configure GCM system-wide; Compose also overrides host credential settings.
RUN git-credential-manager configure --system \
    && git config --system credential.gitHubAuthModes devicecode \
    && git config --system credential.credentialStore cache \
    && git config --system credential.cacheOptions "--timeout ${GCM_CACHE_TIMEOUT}" \
    && chmod 644 /etc/gitconfig

# =============================================================================
# Playwright system dependencies (all three engines).
#
# Installs the ~220 apt packages browsers need to render using Playwright's
# own OS-aware resolver — far more reliable than hand-curating package names,
# which drift between Debian releases. This installs *system libraries only*:
# it does NOT download browser binaries or install a project's node_modules.
# Those belong to each project's own `bun install` + `bunx playwright install`,
# which populates the shared /home/node/.cache/ms-playwright volume (see
# compose). A throwaway global playwright is used purely to invoke install-deps.
# =============================================================================
RUN npm install -g playwright \
    && npx playwright install-deps chromium \
    && npx playwright install-deps firefox \
    && npx playwright install-deps webkit \
    && npm uninstall -g playwright \
    && rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/* /root/.npm \
    && rm -rf /usr/share/doc/* /usr/share/man/* /usr/share/info/*

# =============================================================================
# Supabase CLI — installed to a world-readable path for `supabase start`.
# Pinned by default (3.4.0); an empty SUPABASE_VERSION resolves to the latest
# GitHub release instead.
# Done as root so no sudo is required and the binary lands in /usr/local/bin.
# =============================================================================
RUN if [ -n "${SUPABASE_VERSION}" ]; then \
        curl ${CURL_OPTS} "https://github.com/supabase/cli/releases/download/v${SUPABASE_VERSION}/supabase_linux_$(dpkg --print-architecture).tar.gz" | tar -xz -C /usr/local/bin supabase; \
    else \
        curl ${CURL_OPTS} "https://github.com/supabase/cli/releases/latest/download/supabase_linux_$(dpkg --print-architecture).tar.gz" | tar -xz -C /usr/local/bin supabase; \
    fi \
    && chmod +x /usr/local/bin/supabase \
    && supabase --version

# =============================================================================
# GCP — GitHub Copilot CLI (standalone binary, same install as dev-container).
# Downloaded under its release filename because sha256sum -c verifies by name.
# Sign in once with `copilot` then /login; state persists in the copilot-state
# volume (see compose).
# =============================================================================
RUN case "$(dpkg --print-architecture)" in \
        amd64) GCP_ARCH="x64" ;; \
        arm64) GCP_ARCH="arm64" ;; \
        *) echo "Unsupported arch: $(dpkg --print-architecture)" >&2; exit 1 ;; \
    esac \
    && GCP_URL="https://github.com/github/copilot-cli/releases/download/v${GCP_VERSION}" \
    && GCP_FILE="copilot-linux-${GCP_ARCH}.tar.gz" \
    && curl ${CURL_OPTS} "${GCP_URL}/${GCP_FILE}" -o "/tmp/${GCP_FILE}" \
    && curl ${CURL_OPTS} "${GCP_URL}/SHA256SUMS.txt" -o /tmp/SHA256SUMS.txt \
    && (cd /tmp && grep " ${GCP_FILE}\$" SHA256SUMS.txt | sha256sum -c -) \
    && tar -xzf "/tmp/${GCP_FILE}" -C /usr/local/bin copilot \
    && chmod 0755 /usr/local/bin/copilot \
    && rm "/tmp/${GCP_FILE}" /tmp/SHA256SUMS.txt \
    && copilot --version

# =============================================================================
# DinD readiness — point the client at the `docker:dind` sidecar.
#
# The daemon runs in a sibling service that shares this container's network
# namespace (see docker-compose.yml), so it and the Supabase services are all
# reachable at 127.0.0.1:*. No host socket bind-mount or group membership is
# needed; DOCKER_HOST is supplied by the compose file.
# =============================================================================
ENV DOCKER_HOST=tcp://127.0.0.1:2375

# Pre-create the Playwright cache and Copilot state dirs with correct ownership
# so named volumes mounted here (see compose) come up owned by node, not root.
RUN mkdir -p ${USER_HOME}/.cache/ms-playwright ${USER_HOME}/.copilot \
    && chown -R ${USERNAME}:${USERNAME} ${USER_HOME}/.cache ${USER_HOME}/.copilot

# sb — Supabase command menu (run `sb`).
COPY --chmod=0755 scripts/sb /usr/local/bin/sb

# =============================================================================
# Bun — installed for the node user (installs under ${USER_HOME}/.bun).
# =============================================================================
USER ${USERNAME}
WORKDIR ${USER_HOME}
RUN curl ${CURL_OPTS} https://bun.sh/install | bash -s "bun-v${BUN_VERSION}" \
    && bun --version

# =============================================================================
# Shell helpers — xvfb-start/xvfb-stop and portable git-check/git-check-remote.
# Baked into the image and sourced from .bashrc in new terminals.
# =============================================================================
# The exec bit is not required (we `source` the file), so skip chmod — some base
# images set attributes that make chmod on copied files fail with EPERM.
COPY scripts/bash-functions.sh ${USER_HOME}/bash-functions.sh
RUN printf '\nsource "%s"\n' "${USER_HOME}/bash-functions.sh" >> ${USER_HOME}/.bashrc

# =============================================================================
# Final working directory — projects are bind-mounted here (see compose).
# =============================================================================
WORKDIR /workspace
CMD ["sleep", "infinity"]
