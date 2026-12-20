# Release Artifacts Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Publish a GitHub release in each BLUMIX-OS project repository when an image version is published, attaching that project's build artifact and an English README.

**Architecture:** Extend the existing image matrix in `.github/workflows/publish-images.yml` with repository/artifact metadata and add a release step after build/push. A standalone bash script pulls the just-pushed image by digest from GHCR, extracts the project artifact from a throwaway container, renders an English release README from a template, and creates or updates the release in the target repository with `gh`.

**Tech Stack:** GitHub Actions, Bash, Docker CLI, GitHub CLI (`gh`), Docker Buildx metadata outputs.

**Spec:** `docs/superpowers/specs/2026-12-20-release-artifacts-design.md`

## Global Constraints

- Secret `RELEASES_TOKEN` is a fine-grained PAT with `Contents: Read and write` on `BLUMIX-OS/blumix`, `BLUMIX-OS/blumix-snes`, and `BLUMIX-OS/blumix-esp`.
- Do not attach full Docker image archives; attach only the project artifact and `README.md`.
- Release tag is the same version tag as the image publish (`v*`).
- Pre-release tags contain `-`.
- Release target refs when tag does not exist: `main` for `blumix`, `develop` for `blumix-snes` and `blumix-esp`.
- Release README and release body are in English.
- Do not stage or commit the existing uncommitted `Dockerfile.esp` change.
- Push the finished change to `main` as requested by the user.

## Review Focus

- Missing `RELEASES_TOKEN`: release step must fail with a clear message before Docker/gh work; pinned by missing-token test in Task 1.
- Rerunning a published tag: existing release must be updated and assets replaced instead of failing; pinned by existing-release test in Task 1.
- Artifact missing/empty or container command failure: must fail before creating a release; pinned by missing-artifact test in Task 1.
- Pre-release tag: must be marked prerelease; pinned by prerelease test in Task 1.
- Unsubstituted placeholders or bad asset names in generated README: pinned by template rendering test in Task 2. Use `{{NAME}}` placeholders because README commands contain `$DISPLAY` and other shell variables.

---

### Task 1: Release publisher script with stubbed CLI tests

**Files:**
- Create: `.github/scripts/publish-release.sh`
- Create: `.github/scripts/test-publish-release.sh`

**Interfaces:**
- Consumes environment variables:
  - `GH_TOKEN`, `TAG`, `IMAGE`, `GHCR_OWNER`, `IMAGE_DIGEST`, `TARGET_REPO`, `SOURCE_REF`, `ARTIFACT_PATH`, `ASSET_PATTERN`, `NOTES_TEMPLATE`, `DOCKERHUB_USER` (required)
  - `PREPARE_CMD` (optional; empty for no build step)
- Produces:
  - `release-notes.md` in the current working directory (rendered release notes)
  - `release-assets/<artifact-name>` and `release-assets/README.md`
  - GitHub release in `TARGET_REPO` via `gh`

- [ ] **Step 1: Write the failing shell test**

Create `.github/scripts/test-publish-release.sh` using stubbed `docker` and `gh` executables in a temporary `PATH`. Tests must cover:
1. Stable new release (`TAG=v0.1.0`, `IMAGE=blumix`, `PREPARE_CMD=make`, `SOURCE_REF=main`): verifies pull of `ghcr.io/blumix-os/blumix@sha256:<digest>`, container creation with `sh -c make`, `docker cp` from `/blumix/build/kernel.iso`, rendered notes have no `{{...}}` placeholders, `gh release create` receives `--repo BLUMIX-OS/blumix`, `--target main`, `--title v0.1.0`, `--prerelease=false`, `release-assets/README.md`, and `release-assets/blumix-0.1.0.iso`.
2. Existing prerelease (`TAG=v0.1.0-rc1`, `IMAGE=blumix-esp`, `PREPARE_CMD=make qemu-image`, `SOURCE_REF=develop`, `GH_VIEW_EXISTING=1`): verifies `gh release edit` with `--prerelease=true` and `gh release upload --clobber` with `release-assets/blumix-esp-0.1.0-rc1-flash_image.bin`, and no `gh release create`.
3. No prepare command (`IMAGE=blumix-snes`, `PREPARE_CMD=""`): verifies `docker create` has no `sh -c` command and asset is `release-assets/blumix-snes-1.2.3.sfc`.
4. Missing token (`GH_TOKEN=""`): exits non-zero, mentions `RELEASES_TOKEN`, and makes no `docker`/`gh` calls.
5. Missing artifact (stub `docker cp` does not create destination): exits non-zero and makes no `gh release create`/`edit`/`upload` calls.

The test harness must exit non-zero when any assertion fails, print `PASS` per case, and use a temp directory as `cwd` containing a `template.md` with all placeholders.

- [ ] **Step 2: Run the test to verify it fails**

Run: `bash .github/scripts/test-publish-release.sh`
Expected: FAIL because `.github/scripts/publish-release.sh` does not exist.

- [ ] **Step 3: Implement `.github/scripts/publish-release.sh`**

Implement `#!/usr/bin/env bash` with `set -euo pipefail`:
- Validate required env vars; for `GH_TOKEN` print `::error::RELEASES_TOKEN secret is not configured` and exit 1.
- `VERSION="${TAG#v}"`; `asset_name="${ASSET_PATTERN//'\{version\}'/$VERSION}"`.
- Image ref: `ghcr.io/${GHCR_OWNER}/${IMAGE}@${IMAGE_DIGEST}`; `docker pull "$image_ref"`.
- Create named container `release-extract-${IMAGE}` (clean up via `trap` on EXIT); if `PREPARE_CMD` non-empty pass `sh -c "$PREPARE_CMD"`; `docker start -a` only when `PREPARE_CMD` non-empty; `docker cp "$container:$ARTIFACT_PATH" "release-assets/$asset_name"`; test `-s`.
- Render template to `release-notes.md` using `sed` substitutions for `{{TAG}}`, `{{VERSION}}`, `{{IMAGE}}`, `{{GHCR_OWNER}}`, `{{DOCKERHUB_USER}}`, `{{TARGET_REPO}}`, `{{ARTIFACT_NAME}}`; copy to `release-assets/README.md`.
- `prerelease=false`; if `TAG` contains `-`, `prerelease=true`.
- If `gh release view "$TAG" --repo "$TARGET_REPO"` succeeds: `gh release edit` title/notes/prerelease, then `gh release upload --clobber` both assets. Otherwise `gh release create "$TAG"` with `--repo`, `--target "$SOURCE_REF"`, `--title "$TAG"`, `--notes-file release-notes.md`, `--prerelease="$prerelease"`, and both asset paths.

- [ ] **Step 4: Run tests and shell syntax check to verify pass**

Run: `bash .github/scripts/test-publish-release.sh && bash -n .github/scripts/publish-release.sh`
Expected: all cases PASS, exit 0.

- [ ] **Step 5: Commit**

```bash
git add .github/scripts/publish-release.sh .github/scripts/test-publish-release.sh docs/superpowers/specs/2026-12-20-release-artifacts-design.md docs/superpowers/plans/2026-12-20-release-artifacts.md
git commit -m "feat: add release publisher script"
```

---

### Task 2: Release README templates, workflow integration, and docs

**Files:**
- Create: `.github/release-notes/blumix.md`
- Create: `.github/release-notes/blumix-snes.md`
- Create: `.github/release-notes/blumix-esp.md`
- Modify: `.github/workflows/publish-images.yml`
- Modify: `README`

**Interfaces:**
- Consumes: Task 1 script env contract and placeholder names.
- Produces: workflow matrix fields `repo`, `source_ref`, `artifact_path`, `asset_pattern`, `prepare_cmd`; step id `build`.

- [ ] **Step 1: Add the three English release README templates**

Each template must contain:
- Heading with the project/image and `{{TAG}}`, one short English description, and repository link.
- `## Docker images` section with `docker pull ghcr.io/blumix-os/{{IMAGE}}:{{VERSION}}` and `docker pull {{DOCKERHUB_USER}}/{{IMAGE}}:{{VERSION}}`, plus registry/version tag note.
- `## Run` section with the image's correct Docker run command:
  - `blumix`: `docker run --rm -it ghcr.io/blumix-os/blumix:{{VERSION}}`
  - `blumix-snes`: X11 command from root README (`-e DISPLAY="$DISPLAY"`, `/tmp/.X11-unix`, `.Xauthority`)
  - `blumix-esp`: `docker run --rm -it ghcr.io/blumix-os/blumix-esp:{{VERSION}}` with Ctrl+A then X note
- `## Release assets` listing `{{ARTIFACT_NAME}}` and `README.md`, with usage instructions:
  - `blumix`: bootable GRUB ISO; `qemu-system-i386 -cdrom {{ARTIFACT_NAME}} -no-reboot -no-shutdown`
  - `blumix-snes`: SNES ROM `blumix.sfc` for an emulator/flash cart
  - `blumix-esp`: merged 4 MB ESP32 flash image; `python -m esptool --chip esp32 write_flash 0x0 {{ARTIFACT_NAME}}` and QEMU `-drive file={{ARTIFACT_NAME}},if=mtd,format=raw`

Only `{{TAG}}`, `{{VERSION}}`, `{{IMAGE}}`, `{{GHCR_OWNER}}`, `{{DOCKERHUB_USER}}`, `{{TARGET_REPO}}`, `{{ARTIFACT_NAME}}` placeholders are allowed; no unresolved `{{` at render time.

- [ ] **Step 2: Extend the workflow matrix and add release step**

Modify `.github/workflows/publish-images.yml`:
- Matrix additions:
  - `blumix`: `repo: blumix`, `source_ref: main`, `artifact_path: /blumix/build/kernel.iso`, `asset_pattern: blumix-{version}.iso`, `prepare_cmd: make`
  - `blumix-snes`: `repo: blumix-snes`, `source_ref: develop`, `artifact_path: /blumix-snes/blumix.sfc`, `asset_pattern: blumix-snes-{version}.sfc`, `prepare_cmd: ""`
  - `blumix-esp`: `repo: blumix-esp`, `source_ref: develop`, `artifact_path: /blumix-esp/build-qemu/flash_image.bin`, `asset_pattern: blumix-esp-{version}-flash_image.bin`, `prepare_cmd: make qemu-image`
- Add `id: build` to `Build and push`.
- Add final step `Publish release` running `bash .github/scripts/publish-release.sh` with env mapping from matrix, `steps.ghcr.outputs.owner`, `steps.build.outputs.digest`, `secrets.RELEASES_TOKEN` as `GH_TOKEN`, `secrets.DOCKERHUB_USERNAME` as `DOCKERHUB_USER`, and `NOTES_TEMPLATE: .github/release-notes/${{ matrix.image }}.md`.

- [ ] **Step 3: Update root README**

Update `README` to document:
- Each published version also creates a release in the corresponding project repo with the artifact (`blumix-<version>.iso`, `blumix-snes-<version>.sfc`, `blumix-esp-<version>-flash_image.bin`) and English `README.md`.
- Required secret `RELEASES_TOKEN` (fine-grained PAT, Contents read/write on the three repos).
- Release target refs and idempotent reruns.
- Repository structure entries for `.github/release-notes/` and `.github/scripts/`.
- Contributor test command: `bash .github/scripts/test-publish-release.sh`.

- [ ] **Step 4: Verify configuration and templates**

Run:
```bash
bash .github/scripts/test-publish-release.sh
python3 -c 'import yaml; yaml.safe_load(open(".github/workflows/publish-images.yml"))'
bash -n .github/scripts/publish-release.sh
```
Also render each template using `sed` with sample values and verify no `{{` remains and each has the expected `docker pull`, `docker run`, `{{ARTIFACT_NAME}}`-replaced usage.
Expected: all pass.

- [ ] **Step 5: Commit**

```bash
git add .github/workflows/publish-images.yml .github/release-notes README
git commit -m "feat: publish project releases with artifacts and README"
```

---

### Task 3: Final verification and push to main

**Files:**
- No file changes expected.

- [ ] **Step 1: Verify working tree** — `git status --short`, confirm only `Dockerfile.esp` remains modified/untracked and our commits contain only intended files.

- [ ] **Step 2: Run all checks** — test script, YAML parse, shell syntax, and `git log --oneline -3`.

- [ ] **Step 3: Push** — `git push origin main` (user requested pushing to main).
