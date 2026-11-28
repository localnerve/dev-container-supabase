# dev-container-supabase

> A standalone webdev workstation for local Supabase development

This project delivers a Linux web development workstation optimized for Docker Desktop on macOS, packaged as a `docker compose` service rather than a VS Code `.devcontainer`. It replicates a typical project's devcontainer for Node.js 24 + Bun, the Supabase CLI, Xvfb/x11vnc for headful browser debugging, and Playwright system dependencies — while adopting the standalone-project layout of the [`dev-container`](../dev-container) reference (a `Dockerfile` + `docker-compose.yml` + docs/scripts you build and run directly).

The workstation is purpose-built for running a **local Supabase stack**: it ships the Supabase CLI and pairs with a `docker:dind` sidecar that runs the Docker daemon in the workstation's own network namespace. That shared netns is what lets `supabase start` bring up its service containers *and* have the CLI reach them at `127.0.0.1:5432x` — something a plain host-socket (DooD) setup cannot do, because DooD publishes those ports to the host's loopback instead of the container's. See [docs/security/dind-dood-security.md](docs/security/dind-dood-security.md).

![Compose Visualization](docs/architecture.svg)

## Release Notes

### v1.3.0

* Added GCM@3.1.0 with 30 day inmem cache.

### Versions

| Package | Version(s) |
| --- | --- |
| Node | 24 (via the Dev Containers base image) |
| Bun | 1.4.5 |
| Git Credential Manager | 3.1.0 |
| Supabase CLI | 3.4.0 (default; pin or set empty for "latest" via `SUPABASE_VERSION`) |
| Docker CLI | bookworm stable (client only; daemon is the `dind` sidecar) |
| DinD daemon | 29.10.1 (pin via `DIND_VERSION`; matches a typical host Docker client) |

> Update Node/Bun/GCM/Supabase/DinD pins in [docker-compose.yml](docker-compose.yml) (build args / image tag), or override per-machine from `.env`.

### Features

* Node.js 24 (Dev Containers `typescript-node` base image) + Bun
* Supabase CLI for `supabase start` / local stack orchestration
* Docker-in-Docker (`docker:dind` sidecar sharing this container's network namespace) so the Supabase CLI launches its service containers *and* reaches them at `127.0.0.1:5432x`
* Playwright system dependencies (all three engines — Chromium, Firefox, WebKit)
* Xvfb + x11vnc for headful browser debugging, with on-demand start/stop helpers:
    * `xvfb-start` — start Xvfb and a localhost-only VNC server (attach via the forwarded port 5900)
    * `xvfb-stop` — stop both
* Named volume for a shared Playwright browser-binary cache across rebuilds
* Git Credential Manager for HTTPS Git authentication, with a 30-day in-memory cache
* Portable shell helpers: `git-check`, `git-check-remote`
* Custom seccomp profile so Chromium's zygote sandbox runs under Docker's default profile

## Usage

Build and run the stack (a `supabase-dev` workstation + a `dind` daemon sidecar):

```bash
cp .env.example .env        # then set PROJECTS_PATH, SSH_AUTH_SOCK, and DIND_VERSION for your machine
docker compose up -d
```

Attach to the running `supabase-dev` container from a terminal on the host:

```bash
docker compose exec supabase-dev bash
```

For HTTPS Git remotes, Git Credential Manager uses GitHub device-code sign-in
and an in-memory cache, like the sibling workstation. Credentials expire after
`GCM_CACHE_TIMEOUT` seconds (default: 30 days) and are lost when the container
stops. The read-only host Git identity is retained, but Compose selects GCM
instead of host credential helpers. SSH remotes continue to use the forwarded
SSH agent. Rebuild after changing the GCM version or cache timeout:

```bash
docker compose up -d --build
```

If GitHub credentials become stale, clear them inside the container and retry:

```bash
printf 'protocol=https\nhost=github.com\n' | git credential-manager erase
```

`git-check` checks access to `origin`, and `git-check-remote` fetches and
compares the current branch with its upstream. Either may prompt for GCM
authentication on HTTPS remotes. A successful check does not necessarily mean
credentials were cached (for example, a public or SSH remote may not use GCM).

Inside the container, open one of your projects (mounted at `/workspace`) and start the local Supabase stack:

```bash
cd /workspace/<your-project>
bun install && bunx playwright install --with-deps chromium   # first time only
supabase start
supabase migration up
supabase status --output env   # prints API URL, publishable key, service-role key
```

> `supabase status` (and most Supabase CLI commands) must run **inside a linked project directory** — one with a `.env` created by `supabase init` — *after* `supabase start`. Run it elsewhere and you'll get `Not linked.` plus a "failed to inspect container health" error; that means "no local stack is running here", not a broken installation.

`supabase start` publishes its local-stack ports into the shared netns, and the `dind` service forwards them out onto your Mac. From a terminal on the host they are reachable at:

| Port | Service (verified for Supabase CLI 3.4.x) |
| --- | --- |
| 54321 | Kong API gateway (`API_URL`; also `/rest/v1`, `/functions/v1`, `/graphql/v1`) |
| 54322 | Postgres direct (TCP; binary protocol, not HTTP) |
| 54323 | Studio dashboard (`STUDIO_URL`) |
| 54324 | MailPit (local SMTP/webmail for dev email) |

> Exact port roles shift between Supabase CLI versions — check `supabase status --output env` for the authoritative mapping.

To view a headed browser live, run `xvfb-start` in the container and connect a VNC client to `localhost:5900`. Always run `xvfb-stop` when finished.

## Seccomp Maintenance

The custom profile [chrome.json](chrome.json) adds the Chromium zygote/sandbox syscalls Docker blocks by default, so the browser sandbox works without `seccomp=unconfined`. To regenerate it from a fresh copy of Docker's default profile:

```bash
curl -fsSL https://raw.githubusercontent.com/moby/profiles/refs/heads/main/seccomp/default.json -o ./seccomp/docker-default.json
./scripts/update-chrome-seccomp.sh --input seccomp/docker-default.json --out chrome.json
```

## Documentation

* [New Project Guide](docs/new-project-guide.md) — take a new external Supabase project from scaffold to running local stack in this workstation, with a minimal Bun/TypeScript starter in [examples/basic-app](examples/basic-app).
* [Architecture](docs/architecture.md) — the compose stack and shared-netns topology.

Edit [architecture.mmd](docs/architecture.mmd) and run `./scripts/generate-docs.sh` to regenerate the architecture Markdown and SVG.

## Security

* [Security profile](docs/security/security.md) — the two real decisions (the privileged `dind` sidecar and the seccomp profile) and what each does and does not protect against.
* [Why DinD, not DooD](docs/security/dind-dood-security.md) — why Supabase's localhost reach *requires* Docker-in-Docker here, plus the trade-offs it accepts over DooD.
