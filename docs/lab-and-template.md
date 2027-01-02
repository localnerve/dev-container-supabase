# Lab and Template: the Two Roles of This Repo

This repo does two jobs:

1. **Lab.** A disposable place to try new tools, `sb` commands, CLI versions and Docker setups. Work on throwaway or copied projects here, so breaking something costs nothing.
2. **Template source.** Once something works, it goes into [examples/basic-app/.devcontainer](../examples/basic-app/.devcontainer), the folder you copy into real projects.

Real projects don't depend on the lab. Each one has its own container, Docker daemon, databases and volumes, and keeps working if the lab is broken or deleted.

- [How the pieces fit](#how-the-pieces-fit)
- [Start a project from the template](#start-a-project-from-the-template)
- [Update a project from the template](#update-a-project-from-the-template)
- [Workflow 1: add an `sb` command or bash function](#workflow-1-add-an-sb-command-or-bash-function)
- [Workflow 2: upgrade the Supabase CLI](#workflow-2-upgrade-the-supabase-cli)
- [Workflow 3: update Docker-in-Docker](#workflow-3-update-docker-in-docker)
- [Workflow 4: trial a major Node or Bun version](#workflow-4-trial-a-major-node-or-bun-version)
- [Bring a project's fix back to the lab](#bring-a-projects-fix-back-to-the-lab)
- [What is still manual](#what-is-still-manual)

Version numbers in the workflows are made-up examples.

## How the pieces fit

There are three places to test, and each proves something different:

| Place | How you open it | What it proves |
| --- | --- | --- |
| **Workstation** | `docker compose up -d`, then `docker compose exec supabase-dev bash` | Tool versions, `sb`, migrations, backups |
| **Starter** | Open `examples/basic-app` in VS Code, "Reopen in Container" | The actual `.devcontainer` that projects get |
| **Real project** | Open it in VS Code, "Reopen in Container" | That the change works for that project |

The workstation and the starter are built differently. They share `sb`, `bash-functions.sh` and (by convention) version numbers, but each has its own Dockerfile and its own kind of Docker-in-Docker. **A change isn't ready for projects until it has worked in the starter too.**

Both use ports 54321–54324, so run one at a time: `docker compose down` before opening the starter or a project in VS Code.

The starter ships without a Supabase config. The first time you test in it, run `supabase init` before `sb start`, and leave the generated `supabase/config.jsonc` and `supabase/.gitignore` out of your commits.

### Who owns which file

In a project's `.devcontainer`:

| File | Owner | When updating |
| --- | --- | --- |
| `Dockerfile`, `sb`, `bash-functions.sh` | Template | Replaced |
| `devcontainer.json` | Shared | Merged: versions and the Docker add-on come from the template; ports, extensions, extra features and `postCreateCommand` belong to the project |
| `template-version` | `scripts/template` | Rewritten; commit it, but don't edit it |

Keep a project's own additions in `devcontainer.json`, not in the `Dockerfile`, so that updates don't collide with them.

### Where versions are set

| Tool | Workstation | Starter |
| --- | --- | --- |
| Supabase CLI, Bun, Copilot CLI | `.env`, `.env.example`, `docker-compose.yml`, `Dockerfile` | `devcontainer.json` → `build.args` |
| Node | The same four files (`NODE_MAJOR`) | `FROM` line in `Dockerfile` |
| Docker daemon | `.env`, `.env.example`, `docker-compose.yml` (`DIND_VERSION`) | `devcontainer.json` → `features` |

Your local `.env` wins over the defaults in the other files. If a version bump seems to do nothing, check `.env` first. When you keep a new version, also update the Versions table in the [README](../README.md).

To trial a version without editing any files, set it for a single command:

```bash
SUPABASE_VERSION=3.5.0 docker compose up -d --build
```

The next plain `docker compose up -d --build` goes back to the version in `.env`.

## Start a project from the template

On the Mac, from the lab folder:

```bash
cd ~/projects/dev-container-supabase
./scripts/template new ~/projects/my-app
```

This adds `.devcontainer` to the project, keeps the copied Git identity out of its repo, and records the lab version in `.devcontainer/template-version`. Review and commit the result, then open the project in VS Code and choose "Reopen in Container".

If the project already has a hand-made `.devcontainer`, `new` refuses to touch it. Work on a branch: rename the old folder, run `new`, carry the project's own settings over into the new `devcontainer.json`, and delete the old folder.

## Update a project from the template

Nothing changes in a project until you do this. Commit the project's work and start a branch there. Then, on the Mac, from the lab folder:

```bash
./scripts/template diff ~/projects/my-app      # what would change
./scripts/template update ~/projects/my-app    # change it
```

`update` replaces the template-owned files and merges `devcontainer.json`, so the project's own ports, features and commands stay. It never commits, so you can review with `git diff` in the project. It stops, or asks you to decide, in these cases:

| Situation | What to do |
| --- | --- |
| The template has uncommitted changes | Test and commit them in the lab first |
| The project has uncommitted changes in `.devcontainer` | Commit them |
| The project changed a template-owned file | [Bring the change back to the lab](#bring-a-projects-fix-back-to-the-lab), or drop it with `--force` |
| The same lines of `devcontainer.json` changed on both sides | Fix the `<<<<<<<` sections it leaves in the file |
| The project was copied by hand, so has no `template-version` | Name the version it came from, once: `update --from v1.4.0 ~/projects/my-app` |

Next, in the project's container, run `sb backup before-update`. In VS Code, run "Dev Containers: Rebuild Container", then `sb start`, and check the app. Commit when you're happy.

**To undo:** before committing, run the undo command that `update` printed, in the project; afterwards, revert the commit. Then rebuild. If the data was affected, run `sb restore before-update`.

## Workflow 1: add an `sb` command or bash function

Example: add `sb lint`, which runs `supabase db lint`.

**1. Edit [scripts/sb](../scripts/sb).** A command needs three small changes:

```bash
# next to the other everyday commands
cmd_lint()   { enter_project; run supabase db lint; }

# in main(), add it to the list of allowed commands
start|stop|status|new|up|list|diff|types|test|lint|reset|...

# in cmd_help()
  sb lint               supabase db lint
```

Keep `sb` local-only: never pass `--remote`. The tests check for this.

**2. Try it without rebuilding.** In the workstation, run your edited copy directly against a throwaway project:

```bash
cd /workspace/sb-trial
bash /workspace/dev-container-supabase/scripts/sb lint
```

**3. Add a test** to [tests/sb.sh](../tests/sb.sh). The first argument is the CLI command you expect `sb` to run:

```bash
expect "db lint" lint
```

**4. Sync the starter and run the tests**, from the repo root in the workstation:

```bash
./scripts/sync-example.sh
bash tests/sb.sh && bash tests/git-helpers.sh
```

The `sb` tests fail if you forget to sync.

**5. Check the starter.** Run `docker compose down`, open `examples/basic-app` in VS Code, rebuild its container and run `sb lint`.

**6. Release and propagate.** Commit and tag the lab, then [update each project](#update-a-project-from-the-template) that wants it. To use the new `sb` in a project before its next rebuild, run this in the project's container:

```bash
sudo install -m 0755 .devcontainer/sb /usr/local/bin/sb
```

**For a bash function,** the steps are the same with [scripts/bash-functions.sh](../scripts/bash-functions.sh). Try it with `source /workspace/dev-container-supabase/scripts/bash-functions.sh`, and add tests to [tests/git-helpers.sh](../tests/git-helpers.sh) or a new file beside it. Use a bash function only for something that must change your current shell, such as setting `DISPLAY`. Otherwise an `sb` command is easier to test.

## Workflow 2: upgrade the Supabase CLI

Example: 3.4.0 to 3.5.0, tested against a copy of a real project, `my-app`, with its real local data.

Read the release notes first. For a major version, look for a migration guide like [the one for v3](https://supabase.com/docs/guides/local-development/cli/migrating-to-v3).

### Prepare: back up the real project

In `my-app`'s own container, still on the old version:

```bash
sb backup before-3.5.0
supabase db dump --data-only -f supabase/.sb-backups/before-3.5.0.sql
```

These are two different safety nets. `sb backup` is an exact copy, but is only meant for the same CLI version. The SQL dump covers database rows only, but can be read and loaded elsewhere.

> Backups contain real data. They stay out of Git, but they are ordinary files in the project folder, so deleting the folder deletes them.

### Test: in the lab, on a copy

On the Mac, make the copy and bring the backup along. Start the lab on the **old** version:

```bash
cd ~/projects
git clone my-app my-app-trial
mkdir -p my-app-trial/supabase/.sb-backups
cp -R my-app/supabase/.sb-backups/before-3.5.0 my-app-trial/supabase/.sb-backups/

cd dev-container-supabase && docker compose up -d
```

In the workstation, load the real data and confirm that it works *before* changing anything:

```bash
cd /workspace/my-app-trial
sb restore before-3.5.0
sb stop
```

> If `sb` says the backup belongs to a different project, `my-app` has no `project_id` in its Supabase config, so its folder name is used instead. Run `export SUPABASE_PROJECT_ID=my-app` and try again.

On the Mac, switch the lab to the new version:

```bash
SUPABASE_VERSION=3.5.0 docker compose up -d --build
```

Back in the workstation:

```bash
supabase --version
cd /workspace/my-app-trial
sb start               # does the existing data still open?
sb list                # are all migrations still recorded?
sb diff                # ideally, no unexpected schema changes
sb types /tmp/new.ts   # compare with the project's current types
sb test                # if the project has database tests
sb reset               # last: do the migrations still replay from scratch?
```

Run the app's own tests too. Then try `sb backup` and `sb restore` once on the new version, since you'll rely on them.

### If it fails

The real project hasn't been touched. Return the lab to the old version with a plain `docker compose up -d --build`, and run `sb restore before-3.5.0` in the copy to try again.

If only the old *data* won't open, the new version may need a fresh database. In the copy:

```bash
supabase stop --no-backup    # deletes the copy's local data
sb start                     # rebuilds from migrations and seed.sql
```

If your migrations and `seed.sql` recreate everything you need, that's all there is to do. Otherwise, load the SQL dump with `supabase db query -f <file>`. Expect to resolve duplicates if migrations or `seed.sql` already insert some of the same rows.

### Propagate

1. Set the new version in the lab: [all the places listed above](#where-versions-are-set), including the starter's `devcontainer.json`.
2. Rebuild the starter in VS Code, then run `sb start`.
3. Commit and tag the lab.
4. [Update the real project](#update-a-project-from-the-template). You already have `before-3.5.0`, but take a new backup if you've worked in it since.
5. Update the CLI version in the project's CI, if it's pinned there.

**To undo in the real project:** put the old version back in `devcontainer.json`, rebuild, and run `sb restore before-3.5.0`.

Once you're happy, run `supabase stop --no-backup` in the trial copy, then delete `my-app-trial`.

## Workflow 3: update Docker-in-Docker

The lab and the projects get their Docker daemon in different ways, so this is two separate updates:

| | Workstation | Starter and projects |
| --- | --- | --- |
| Comes from | The `docker:<version>-dind` image | The `docker-in-docker` devcontainer feature |
| Set by | `DIND_VERSION` | `"ghcr.io/devcontainers/features/docker-in-docker:4"` |
| Data lives in | The `dind-data` volume | Volumes belonging to that devcontainer |

**Passing in the workstation says nothing about the feature.** Test that in the starter.

### The workstation

Example: 29.10.1 to 30.0.0. The daemon's volume holds every lab project's database, so run `sb backup before-dind` in each project you care about. Then, on the Mac:

```bash
docker compose down
DIND_VERSION=30.0.0 docker compose up -d
docker compose exec supabase-dev docker version    # check the Server version
```

In the workstation, run `sb start` in a project and check its data.

- **If it works:** set the version in `.env`, `.env.example` and `docker-compose.yml`. Do this before the next `docker compose up`, which would otherwise go back to the old daemon.
- **If it doesn't:** run `docker compose down`, then a plain `docker compose up -d`.
- **If the old daemon can't read data the new one has changed:** start with an empty volume and restore your backups. This deletes every lab database and downloaded image:

  ```bash
  docker compose down
  docker volume rm dev-container-supabase_dind-data
  docker compose up -d
  ```

  Then run `sb restore before-dind` in each project.

Don't use `docker compose down -v` here. It also deletes the Playwright cache and your Copilot login.

### The starter and projects

Example: feature version 4 to 5.

1. Run `docker compose down`, open `examples/basic-app` in VS Code, and run `sb start` and `sb backup before-dind`.
2. In its `devcontainer.json`, change `docker-in-docker:4` to `docker-in-docker:5`.
3. Delete `.devcontainer/devcontainer-lock.json` if there is one. It pins the exact old version.
4. Rebuild the container. Run `docker version` and `sb start`, and check that the data survived. Then run `sb restore before-dind` to check that restoring works.
5. Commit the lab. In each project, run `sb backup before-dind`, [update from the template](#update-a-project-from-the-template), and repeat steps 3 and 4.

**To undo:** restore the old feature line and lock file, and rebuild. Run `sb restore before-dind` if the data doesn't open.

## Workflow 4: trial a major Node or Bun version

Example: Node 24 to 26 and Bun 1.x to 2.0.0. Change **one at a time**, so you know which one broke something.

**1. Check that the Node image exists.** On the Mac:

```bash
docker manifest inspect mcr.microsoft.com/devcontainers/typescript-node:5-26-bookworm >/dev/null && echo available
```

**2. Make a trial copy of a real project,** so the new version can't alter its `node_modules` or lockfile:

```bash
cd ~/projects && git clone my-app my-app-trial
```

**3. Rebuild the lab with one change:**

```bash
cd ~/projects/dev-container-supabase
NODE_MAJOR=26 docker compose up -d --build       # Node trial
# or
BUN_VERSION=2.0.0 docker compose up -d --build   # Bun trial
```

**4. Test the copy from a clean install,** in the workstation:

```bash
cd /workspace/my-app-trial
node --version && bun --version
rm -rf node_modules
bun install            # or npm install, whichever the project uses
git diff --stat        # did the lockfile change?
bun run typecheck      # then the project's own build, test and lint scripts
```

Start Supabase with `sb start` if the tests need it. Your databases aren't affected by a Node or Bun change.

**5. Keep it or drop it.** To drop it, run a plain `docker compose up -d --build`. To keep it, set the version in [all the lab's places](#where-versions-are-set), then rebuild and check the starter. For Node, the starter's version is the `FROM` line in its `Dockerfile`; for Bun, it's `BUN_VERSION` in `devcontainer.json`.

**6. Replicate it in the real project.** [Update from the template](#update-a-project-from-the-template), then make the changes that belong to the project itself:

- `engines` and `@types/node` in `package.json`
- The Node or Bun version in CI and in your hosting provider's settings
- The updated lockfile

Delete `node_modules` and reinstall after the rebuild. Production may not support the new version yet, so check your host before merging.

## Bring a project's fix back to the lab

Fixes often happen in place, in a project. To find them, on the Mac from the lab folder:

```bash
./scripts/template diff ~/projects/my-app
```

It names the template-owned files the project has changed. In the listing, lines starting with `-` are the project's and `+` are the template's. Copy over by hand only what every project should have:

- **`sb` or `bash-functions.sh`:** put the change in the lab's `scripts/` folder, not in the starter's copy, which `sync-example.sh` overwrites. Then continue from step 3 of [Workflow 1](#workflow-1-add-an-sb-command-or-bash-function).
- **`Dockerfile` or `devcontainer.json`:** edit the starter's copy directly and rebuild it. If the workstation needs the same change, make it in the root `Dockerfile` too.

## What is still manual

- **Bringing fixes back.** `template diff` finds them, but you decide what to copy.
- **Duplicated versions.** Nothing checks that the workstation and the starter use the same versions.
- **Two Dockerfiles.** The workstation isn't built from the template's Dockerfile, which is why the starter has to be tested separately.
