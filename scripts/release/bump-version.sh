#!/usr/bin/env bash
# [core] Sets the version for a release candidate or a stable release and pushes
# the commit; release.yml does the rest. Same behaviour as bump-version.ps1:
# keep them in step. Ported from tkforgeworks/.github/scripts/release/, with the
# version in Godot's files instead of pubspec.yaml.
#
# No git tag is created here: release.yml creates it when it publishes.
#
#   rc     On a release branch vX.Y.Z/main: set X.Y.Z-rc.N (N = one past the
#          highest existing rc tag or the current rc), commit
#          "Release candidate X.Y.Z-rc.N", push.
#   final  On the release branch: set X.Y.Z, commit "X.Y.Z", push, and open the
#          release PR into the default branch if there is none. The stable
#          release is cut when it merges.
#
# Both raise the build number by one. What gets written:
#   project.godot       config/version                        X.Y.Z[-rc.N]
#   export_presets.cfg  version/code (Android)                BUILD
#                       file_version, product_version (exe)   X.Y.Z.BUILD
# Windows versions are numeric because Godot cannot stamp "-rc.N".
#
# The base version comes from the branch name. Pass a second argument to
# override it when the branch is not named that way.
#
# Usage: scripts/release/bump-version.sh <rc|final> [X.Y.Z]
set -euo pipefail

mode="${1:-}"
override="${2:-}"
if [[ "$mode" != "rc" && "$mode" != "final" ]]; then
  echo "Usage: $0 <rc|final> [X.Y.Z]" >&2
  exit 1
fi
if [[ -n "$override" && ! "$override" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "Version override must be X.Y.Z" >&2
  exit 1
fi

cd "$(dirname "${BASH_SOURCE[0]}")/../.."

branch="$(git rev-parse --abbrev-ref HEAD)"
default_branch="$(git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null | sed 's#^origin/##' || true)"
default_branch="${default_branch:-main}"
if [[ "$branch" == "$default_branch" ]]; then
  echo "Releases are cut from a release branch (vX.Y.Z/main), never from $default_branch. Check out the release branch first" >&2
  exit 1
fi
if ! git diff --quiet HEAD -- || ! git diff --cached --quiet; then
  echo "There are uncommitted changes. Commit or stash them first" >&2
  exit 1
fi

# Every field must exist exactly once, or the replacement below would miss it
# or hit the wrong preset.
read_field() { # file, key regex
  local count
  count="$(grep -cE "^$2=" "$1" || true)"
  if [[ "$count" != 1 ]]; then
    echo "$1 must set $2 exactly once (found $count)" >&2
    exit 1
  fi
  sed -nE "s#^$2=\"?([^\"]*)\"?\$#\1#p" "$1"
}
current="$(read_field project.godot config/version)"
build="$(read_field export_presets.cfg version/code)"
read_field export_presets.cfg application/file_version > /dev/null
read_field export_presets.cfg application/product_version > /dev/null

if [[ ! "$current" =~ ^([0-9]+\.[0-9]+\.[0-9]+)(-rc\.([0-9]+))?$ ]]; then
  echo "config/version '$current' is not X.Y.Z[-rc.N]" >&2
  exit 1
fi
current_base="${BASH_REMATCH[1]}"
current_rc="${BASH_REMATCH[3]:-0}"

if [[ -n "$override" ]]; then
  base="$override"
elif [[ "$branch" =~ ^v([0-9]+\.[0-9]+\.[0-9]+)/main$ ]]; then
  base="${BASH_REMATCH[1]}"
else
  base="$current_base"
fi
[[ "$current_base" == "$base" ]] || current_rc=0
build=$((build + 1))

# Tags are created remotely by CI: refresh before numbering the RC.
git fetch --tags --quiet origin || echo "Could not fetch tags: RC numbering uses local tags only" >&2

if [[ -n "$(git tag --list "v$base")" ]]; then
  echo "Tag v$base already exists: $base has shipped" >&2
  exit 1
fi
if [[ "$mode" == "rc" ]]; then
  highest="$current_rc"
  while IFS= read -r tag; do
    if [[ "$tag" =~ -rc\.([0-9]+)$ ]] && (( BASH_REMATCH[1] > highest )); then highest="${BASH_REMATCH[1]}"; fi
  done < <(git tag --list "v$base-rc.*")
  next="$base-rc.$((highest + 1))"
  message="Release candidate $next"
else
  next="$base"
  message="$next"
fi

echo "Bumping $current to $next (build $build)"
sed -i.bak -E "s#^config/version=.*#config/version=\"$next\"#" project.godot
sed -i.bak -E \
  -e "s#^version/code=.*#version/code=$build#" \
  -e "s#^application/(file|product)_version=.*#application/\1_version=\"$base.$build\"#" export_presets.cfg
rm -f project.godot.bak export_presets.cfg.bak
git add project.godot export_presets.cfg
git commit -m "$message"

echo "Pushing $branch"
git push -u origin "$branch"

if [[ "$mode" == "rc" ]]; then
  echo "release.yml will build $next and publish the prerelease (CI creates tag v$next)"
else
  open="$(gh pr list --head "$branch" --base "$default_branch" --json number --jq length)"
  if (( open > 0 )); then
    echo "Pull request already exists: pushed update"
  else
    echo "Creating pull request into $default_branch"
    gh pr create --base "$default_branch" --head "$branch" --title "Release $next" --body "Release $next. Merging cuts the stable release."
  fi
fi
