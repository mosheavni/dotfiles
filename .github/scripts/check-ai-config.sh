#!/bin/bash

# Checks ai/.claude/settings.shared.json and the settings merge of
# ai/sync-ai-config.sh. Runs in CI (.github/workflows/ai-config.yml) and locally.
# Needs jq and the claude CLI; touches nothing outside a temp directory.

set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
readonly REPO
readonly SHARED="${REPO}/ai/.claude/settings.shared.json"
readonly SYNC="${REPO}/ai/sync-ai-config.sh"

TMP="$(mktemp -d)"
readonly TMP
trap 'rm -rf "$TMP"' EXIT

fail() {
  echo "✗ $*" >&2
  exit 1
}

# AUTO_MODE_CRITIQUE=only: just the AI review of the custom auto mode rules
# (needs credentials, e.g. ANTHROPIC_API_KEY; informational, never fails)
if [ "${AUTO_MODE_CRITIQUE:-}" = "only" ]; then
  mkdir -p "${TMP}/claude"
  cp "$SHARED" "${TMP}/claude/settings.json"
  cd "$TMP" && CLAUDE_CONFIG_DIR="${TMP}/claude" claude auto-mode critique
  exit 0
fi

# --- sync-ai-config.sh: three-way settings merge -------------------------------

sync_fixture() {
  (
    export CLAUDE_CONFIG_DIR="${TMP}/live" CLAUDE_SETTINGS_SHARED="${TMP}/shared.json"
    # shellcheck source=/dev/null
    source "$SYNC"
    sync_settings_into >/dev/null
  )
}

live() {
  jq -c "$1" "${TMP}/live/settings.json"
}

expect() {
  local got
  got="$(live "$1")"
  [ "$got" = "$2" ] || fail "sync: ${3}: expected ${2}, got ${got}"
}

mkdir -p "${TMP}/live"
echo '{"a":1,"gone":true,"obj":{"x":1,"y":2},"list":["s1","s2"],"dropped":["d1"]}' >"${TMP}/shared.json"
sync_fixture
expect . "$(jq -c . "${TMP}/shared.json")" "first run copies the shared file"

# local additions, then the shared file drops and rewords entries
live '.local = "mine" | .list += ["l1"] | .obj.z = 3 | .dropped += ["l2"]' >"${TMP}/live.json"
mv "${TMP}/live.json" "${TMP}/live/settings.json"
echo '{"a":2,"obj":{"x":1},"list":["s1","s3"]}' >"${TMP}/shared.json"
sync_fixture
expect . '{"a":2,"obj":{"x":1,"z":3},"list":["s1","s3","l1"],"dropped":["l2"],"local":"mine"}' "removed entries are pruned, local ones kept"

sync_fixture
expect .list '["s1","s3","l1"]' "a second run changes nothing"
echo "✓ sync-ai-config.sh settings merge"

# --- settings.shared.json: auto mode rules as Claude Code resolves them --------

mkdir -p "${TMP}/claude"
cp "$SHARED" "${TMP}/claude/settings.json"
defaults="$(cd "$TMP" && CLAUDE_CONFIG_DIR="${TMP}/claude" claude auto-mode defaults)"
config="$(cd "$TMP" && CLAUDE_CONFIG_DIR="${TMP}/claude" claude auto-mode config)"

problems="$(jq -rn --argjson d "$defaults" --argjson c "$config" --slurpfile s "$SHARED" '
  ($s[0].autoMode // {}) as $mine
  | ($d | keys[]) as $list
  | (($d[$list] - ($c[$list] // []))[] | "\($list): built-in rule lost (is \"$defaults\" in the list?): \(.[0:70])"),
    ((($mine[$list] // []) - ["$defaults"] - ($c[$list] // []))[] | "\($list): entry not in the resolved config: \(.[0:70])"),
    (($c[$list] // []) | group_by(.)[] | select(length > 1) | "\($list): duplicate entry: \(.[0][0:70])")')"
[ -z "$problems" ] || fail "auto mode config:"$'\n'"$problems"

echo "✓ auto mode config ($(jq -r 'to_entries | map("\(.key) \(.value | length)") | join(", ")' <<<"$config"))"
