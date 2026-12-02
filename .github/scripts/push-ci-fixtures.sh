#!/usr/bin/env bash
set -euo pipefail

fixtures_dir="${1:?fixtures directory is required}"
commit_message="${2:?commit message is required}"

if [ -z "${GH_TOKEN:-}" ]; then
  echo "GH_TOKEN is required" >&2
  exit 1
fi

if [ ! -f "$fixtures_dir/manifest.json" ]; then
  echo "Missing $fixtures_dir/manifest.json" >&2
  exit 1
fi

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
cp -R "$fixtures_dir"/. "$stage"/

cd "$stage"
git init --initial-branch=ci-msil-fixtures
git add --all
git -c user.name='github-actions[bot]' \
    -c user.email='41898282+github-actions[bot]@users.noreply.github.com' \
    commit -m "$commit_message"
encodedBasic="$(printf 'x-access-token:%s' "$GH_TOKEN" | base64 | tr -d '\n')"
git -c "http.$GITHUB_SERVER_URL/.extraheader=AUTHORIZATION: basic $encodedBasic" \
  push --force "$GITHUB_SERVER_URL/$GITHUB_REPOSITORY.git" HEAD:refs/heads/ci-msil-fixtures
