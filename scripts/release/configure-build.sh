#!/usr/bin/env bash
# TF3's build hook: release-godot.yml runs this before every export, with
#   RELEASE_CHANNEL  rc | stable
#   BUILD_MODE       release | debug (debug is the "tuning" build)
# and the secrets release.yml hands it as BUILD_SECRET_1 and BUILD_SECRET_2:
# the Supabase project URL and its public client key.
#
# Writes the gitignored leaderboard config that ships inside the build. Only a
# stable release build may write to the board: every other build just reads it.
set -euo pipefail

: "${RELEASE_CHANNEL:?}" "${BUILD_MODE:?}"
url="${BUILD_SECRET_1:-}"
key="${BUILD_SECRET_2:-}"
if [[ -z "$url" || -z "$key" ]]; then
  echo "::error::SUPABASE_URL and SUPABASE_ANON_KEY must be set to build a release"
  exit 1
fi

allow_submit=false
if [[ "$RELEASE_CHANNEL" == "stable" && "$BUILD_MODE" == "release" ]]; then
  allow_submit=true
fi

cd "$(dirname "${BASH_SOURCE[0]}")/../.."
cat > data/game/leaderboard_config.local.tres <<EOF
[gd_resource type="Resource" script_class="LeaderboardConfig" load_steps=2 format=3]

[ext_resource type="Script" path="res://src/game/services/leaderboard_config.gd" id="1_config"]

[resource]
script = ExtResource("1_config")
base_url = "$url"
anon_key = "$key"
enabled = true
allow_submit = $allow_submit
EOF
echo "Leaderboard configured for $RELEASE_CHANNEL/$BUILD_MODE (score submission: $allow_submit)"
