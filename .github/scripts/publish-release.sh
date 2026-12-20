#!/usr/bin/env bash
set -euo pipefail

if [ -z "${GH_TOKEN:-}" ]; then
  echo "::error::RELEASES_TOKEN secret is not configured" >&2
  exit 1
fi

required_vars=(
  TAG
  IMAGE
  GHCR_OWNER
  IMAGE_DIGEST
  TARGET_REPO
  SOURCE_REF
  ARTIFACT_PATH
  ASSET_PATTERN
  NOTES_TEMPLATE
  DOCKERHUB_USER
)

for name in "${required_vars[@]}"; do
  if [ -z "${!name:-}" ]; then
    echo "::error::required environment variable ${name} is not set" >&2
    exit 1
  fi
done

PREPARE_CMD="${PREPARE_CMD:-}"
VERSION="${TAG#v}"
asset_name="$(printf '%s' "$ASSET_PATTERN" | sed "s/{version}/${VERSION}/g")"
image_ref="ghcr.io/${GHCR_OWNER}/${IMAGE}@${IMAGE_DIGEST}"
container="release-extract-${IMAGE}"

cleanup() {
  docker rm -f "$container" >/dev/null 2>&1 || true
}
trap cleanup EXIT

mkdir -p release-assets

docker pull "$image_ref"

if [ -n "$PREPARE_CMD" ]; then
  docker create --name "$container" "$image_ref" sh -c "$PREPARE_CMD" >/dev/null
  docker start -a "$container"
else
  docker create --name "$container" "$image_ref" >/dev/null
fi

docker cp "${container}:${ARTIFACT_PATH}" "release-assets/${asset_name}"

if [ ! -s "release-assets/${asset_name}" ]; then
  echo "::error::artifact ${ARTIFACT_PATH} was not extracted or is empty" >&2
  exit 1
fi

sed \
  -e "s|{{TAG}}|${TAG}|g" \
  -e "s|{{VERSION}}|${VERSION}|g" \
  -e "s|{{IMAGE}}|${IMAGE}|g" \
  -e "s|{{GHCR_OWNER}}|${GHCR_OWNER}|g" \
  -e "s|{{DOCKERHUB_USER}}|${DOCKERHUB_USER}|g" \
  -e "s|{{TARGET_REPO}}|${TARGET_REPO}|g" \
  -e "s|{{ARTIFACT_NAME}}|${asset_name}|g" \
  "$NOTES_TEMPLATE" > release-notes.md

if grep -Fq '{{' release-notes.md; then
  echo "::error::unresolved placeholder in ${NOTES_TEMPLATE}" >&2
  exit 1
fi

cp release-notes.md release-assets/README.md

prerelease=false
if [[ "$TAG" == *-* ]]; then
  prerelease=true
fi

if gh release view "$TAG" --repo "$TARGET_REPO" >/dev/null 2>&1; then
  gh release edit "$TAG" \
    --repo "$TARGET_REPO" \
    --title "$TAG" \
    --notes-file release-notes.md \
    --prerelease="$prerelease"
  gh release upload "$TAG" \
    --repo "$TARGET_REPO" \
    --clobber \
    "release-assets/README.md" \
    "release-assets/${asset_name}"
else
  gh release create "$TAG" \
    --repo "$TARGET_REPO" \
    --target "$SOURCE_REF" \
    --title "$TAG" \
    --notes-file release-notes.md \
    --prerelease="$prerelease" \
    "release-assets/README.md" \
    "release-assets/${asset_name}"
fi
