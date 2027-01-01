# Per-project Supabase devcontainer. Versions are set in devcontainer.json.
FROM mcr.microsoft.com/devcontainers/typescript-node:5-24-bookworm

ARG BUN_VERSION
ARG SUPABASE_VERSION
ARG GCP_VERSION
ARG CURL_OPTS="-fsSL --retry 5 --retry-delay 2 --retry-all-errors"

USER root
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

RUN apt-get update \
    && apt-get install -y --no-install-recommends xvfb x11-utils x11vnc procps \
    && rm -rf /var/lib/apt/lists/*

# Supabase CLI
RUN curl ${CURL_OPTS} "https://github.com/supabase/cli/releases/download/v${SUPABASE_VERSION:?}/supabase_linux_$(dpkg --print-architecture).tar.gz" \
      | tar -xz -C /usr/local/bin supabase \
    && supabase --version

# GitHub Copilot CLI (checksum-verified; sha256sum -c matches by filename)
RUN GCP_FILE="copilot-linux-$(dpkg --print-architecture | sed 's/amd64/x64/').tar.gz" \
    && GCP_URL="https://github.com/github/copilot-cli/releases/download/v${GCP_VERSION:?}" \
    && cd /tmp \
    && curl ${CURL_OPTS} "${GCP_URL}/${GCP_FILE}" -o "${GCP_FILE}" \
    && curl ${CURL_OPTS} "${GCP_URL}/SHA256SUMS.txt" -o SHA256SUMS.txt \
    && grep " ${GCP_FILE}\$" SHA256SUMS.txt | sha256sum -c - \
    && tar -xzf "${GCP_FILE}" -C /usr/local/bin copilot \
    && chmod 0755 /usr/local/bin/copilot \
    && rm "${GCP_FILE}" SHA256SUMS.txt \
    && copilot --version

# sb menu + shell helpers (synced from dev-container-supabase/scripts)
COPY --chmod=0755 sb /usr/local/bin/sb
COPY --chmod=0644 bash-functions.sh /usr/local/share/supabase-dev/bash-functions.sh

# Owned by node so the copilot-state volume mounted here is writable.
RUN install -d -o node -g node /home/node/.copilot

USER node
ENV PATH="/home/node/.bun/bin:${PATH}"
RUN curl ${CURL_OPTS} https://bun.sh/install | bash -s "bun-v${BUN_VERSION:?}" \
    && bun --version \
    && printf '\nsource /usr/local/share/supabase-dev/bash-functions.sh\n' >> /home/node/.bashrc
