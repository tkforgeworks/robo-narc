#!/usr/bin/env bash
# [core] Lists the builds in the private R2 bucket, or makes a share link for
# one. Same behaviour as share-build.ps1: keep them in step.
#
# A link works for anyone who has it until it expires (7 days at most) or the
# build is deleted (RCs: 30 days after upload). It cannot be recalled early
# except by revoking the read token, so treat it like a password: never put one
# in a ticket, a commit, or a workflow log.
#
# Needs the AWS CLI and the 1Password CLI (op), signed in. The read-only R2 token
# (Object Read only, this bucket only) is read from 1Password on every run and
# never stored. Item fields: username (access key ID), credential (secret access
# key), url (https://<account>.r2.cloudflarestorage.com), bucket-name.
# With more than one 1Password account, set OP_ACCOUNT.
#
# Usage:
#   scripts/release/share-build.sh                              list every build
#   scripts/release/share-build.sh <version> [target] [days]    make a link
#   scripts/release/share-build.sh 0.1.0-rc.1 windows 3
# Targets: web (default), windows, web-tuning, windows-tuning, android
set -euo pipefail

build_name=tf3
op_item="op://Private/tkfw-game-builds-ro"

version="${1:-}"
target="${2:-web}"
days="${3:-7}"
fail() { echo "$1" >&2; exit 1; }
if [[ -n "$version" && ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-rc\.[0-9]+)?$ ]]; then
  fail "Version must be X.Y.Z or X.Y.Z-rc.N"
fi
[[ "$target" =~ ^(web|windows|web-tuning|windows-tuning|android)$ ]] || fail "Unknown target '$target'"
[[ "$days" =~ ^[1-7]$ ]] || fail "Days must be 1 to 7"
for tool in aws op; do
  command -v "$tool" > /dev/null || fail "$tool is not installed"
done

bucket="$(op read "$op_item/bucket-name")"
endpoint="$(op read "$op_item/url")"
AWS_ACCESS_KEY_ID="$(op read "$op_item/username")"
AWS_SECRET_ACCESS_KEY="$(op read "$op_item/credential")"
export AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_REGION=auto AWS_DEFAULT_REGION=auto
# Only this token is used, whatever AWS profile or session the terminal has.
unset AWS_PROFILE AWS_SESSION_TOKEN

if [[ -z "$version" ]]; then
  # Exit code 1 only means that nothing matched.
  builds="$(aws s3 ls "s3://$bucket" --recursive --human-readable --endpoint-url "$endpoint")" ||
    [[ $? == 1 ]] || fail "Could not list the bucket"
  grep "/$build_name/" <<< "$builds" || echo "No $build_name builds are stored"
  exit 0
fi

channel=stable
[[ "$version" == *-rc.* ]] && channel=rc
key="$channel/$build_name/v$version/$build_name-v$version-$target.zip"
# Presigning works for any name, so check that the build is really there.
aws s3api head-object --bucket "$bucket" --key "$key" --endpoint-url "$endpoint" > /dev/null ||
  fail "Could not find $key (wrong version or target, expired, or a token problem)"
link="$(aws s3 presign "s3://$bucket/$key" --expires-in $((days * 86400)) --endpoint-url "$endpoint")"

if [[ -n "${WAYLAND_DISPLAY:-}" ]] && command -v wl-copy > /dev/null; then
  printf '%s' "$link" | wl-copy
elif [[ -n "${DISPLAY:-}" ]] && command -v xclip > /dev/null; then
  printf '%s' "$link" | xclip -selection clipboard
else
  echo "No clipboard tool found (wl-copy or xclip), so here is the link:"
  echo "$link"
  link=""
fi
[[ -z "$link" ]] || echo "Link to $key copied to the clipboard."
echo "It expires in $days day(s)."
