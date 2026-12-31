#!/bin/bash

# Maintain local AI tooling configuration.
#
# - MCP servers (servers.json + the company's ~/corp-mcp.json merged into native
#   per-client entries in Claude/Copilot)
# - Claude settings (settings.shared.json merged into the untracked
#   ~/.claude/settings.json, which keeps company/machine-local entries)
# - Skills from external repos (npx skills), installed and updated
# - Animation skills (their own git clone and installer), installed and updated
# - Plugins enabled in settings.json, installed when missing
#
# Every step is idempotent. Sourcing the script defines the functions without
# running them (CI tests sync_settings_into that way).

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
readonly MCPHUB_SOURCE="${SCRIPT_DIR}/.config/mcphub/servers.json"
readonly CORP_MCP_SOURCE="${HOME}/corp-mcp.json"
# The servers as of the last sync, to tell what was removed since
readonly MCP_BASE="${HOME}/.cache/ai-sync-mcp.json"
readonly CLAUDE_SETTINGS_SHARED="${CLAUDE_SETTINGS_SHARED:-${SCRIPT_DIR}/.claude/settings.shared.json}"
readonly CLAUDE_DIR="${CLAUDE_CONFIG_DIR:-${HOME}/.claude}"
readonly CLAUDE_SETTINGS_TARGET="${CLAUDE_DIR}/settings.json"
# The shared file as of the last sync (untracked), to tell what was removed since
readonly CLAUDE_SETTINGS_BASE="${CLAUDE_DIR}/settings.shared.synced.json"
readonly CLAUDE_MCP_TARGET="${HOME}/.claude.json"
readonly COPILOT_MCP_TARGET="${HOME}/.copilot/mcp-config.json"
# "repo:skill"
readonly SKILLS=(
  "mattpocock/skills:grill-me"
  "mattpocock/skills:grilling" # grill-me only hands off to it
  "mattpocock/skills:teach"
)
readonly ANIMATION_SKILLS_DIR="${HOME}/claude-animation-skills"
readonly LAST_SYNC_FILE="${HOME}/.cache/ai-sync-stamp"

require_commands() {
  local cmd missing=0
  for cmd in "$@"; do
    if ! command -v "$cmd" &>/dev/null; then
      echo "Warning: ${cmd} is not installed." >&2
      missing=1
    fi
  done
  return "$missing"
}

write_file_atomically() {
  local target="$1"
  local content="$2"

  mkdir -p "$(dirname "$target")"
  printf '%s\n' "$content" >"${target}.tmp"
  mv "${target}.tmp" "$target"
}

# --- MCP servers (servers.json is source of truth; translated per client) -----

read_mcphub_servers() {
  if [ ! -f "$MCPHUB_SOURCE" ]; then
    echo "Warning: Source file ${MCPHUB_SOURCE} not found" >&2
    return 1
  fi

  # corp-mcp.json (company servers, outside this public repo) is layered on
  # top; it wins on a name clash. Drop servers marked "disabled": true before
  # they ever reach a client config.
  local sources=("$MCPHUB_SOURCE")
  [ -f "$CORP_MCP_SOURCE" ] && sources+=("$CORP_MCP_SOURCE")

  jq -s '[.[] | .mcpServers // {}] | add | to_entries | map(select(.value.disabled != true)) | from_entries' "${sources[@]}"
}

ensure_mcp_target_file() {
  local target_file="$1"
  local create_if_missing="$2"

  if [ -f "$target_file" ]; then
    return 0
  fi

  if [ "$create_if_missing" = "true" ]; then
    write_file_atomically "$target_file" '{"mcpServers":{}}'
    return 0
  fi

  echo "Warning: Target file ${target_file} not found" >&2
  return 1
}

sync_mcp_servers_into() {
  local target_file="$1"
  local display_name="$2"
  local create_if_missing="${3:-false}"
  local target_format="${4:-native}"
  local source_mcp current_mcp merged_mcp base_mcp='{}'

  ensure_mcp_target_file "$target_file" "$create_if_missing" || return 1

  source_mcp="$(read_mcphub_servers)" || return 1

  if [ "$target_format" = "copilot" ]; then
    source_mcp="$(echo "$source_mcp" | jq 'map_values(
      if .command then
        . + { type: "stdio", tools: ["*"], deferTools: "never" }
      else .
      end
    )')"
  fi

  if [ "$target_format" = "native" ]; then
    # servers.json uses mcphub's `Bearer ${cmd: <command>}` syntax, which Claude
    # Code does not expand (it would send the literal text as the token).
    # Translate it to Claude's headersHelper, which runs the command at connect time.
    # (No `?`/try inside map_values: jq 1.6 drops the entry when it fires.)
    source_mcp="$(echo "$source_mcp" | jq 'map_values(
      if ((.headers.Authorization // "") | test("^Bearer \\$\\{cmd:\\s*.+\\}$")) then
        (.headers.Authorization | capture("^Bearer \\$\\{cmd:\\s*(?<c>.+)\\}$").c) as $c
        | del(.headers.Authorization)
        | (if (.headers | length) == 0 then del(.headers) else . end)
        | . + { headersHelper: ("printf '"'"'{\"Authorization\": \"Bearer %s\"}\\n'"'"' \"$(" + $c + ")\"") }
      else . end
    )')"
  fi

  # Servers added by hand (`claude mcp add`) stay. The source files win on a
  # name clash, and a server removed from them since the last sync is removed.
  [ ! -f "$MCP_BASE" ] || base_mcp="$(cat "$MCP_BASE")"
  current_mcp="$(jq '.mcpServers // {}' "$target_file")" || return 1
  merged_mcp="$(jq -n --argjson base "$base_mcp" --argjson current "$current_mcp" --argjson source "$source_mcp" '
    reduce (($base | keys) - ($source | keys))[] as $name ($current; del(.[$name])) + $source')" || return 1

  if [ "$merged_mcp" = "$current_mcp" ]; then
    return 0
  fi

  write_file_atomically "$target_file" "$(jq --argjson mcp "$merged_mcp" '.mcpServers = $mcp' "$target_file")"
  echo "✓ Synced MCP servers into ${display_name}"
}

# Fails only when neither client could be synced.
sync_all_mcp_servers() {
  local failed=0
  sync_mcp_servers_into "$CLAUDE_MCP_TARGET" "${HOME}/.claude.json" false native || failed=$((failed + 1))
  sync_mcp_servers_into "$COPILOT_MCP_TARGET" "${HOME}/.copilot/mcp-config.json" true copilot || failed=$((failed + 1))
  # Recorded only when both succeeded, so a failed client still gets the removals next time
  [ "$failed" -gt 0 ] || write_file_atomically "$MCP_BASE" "$(read_mcphub_servers)"
  [ "$failed" -lt 2 ]
}

# --- Claude settings (shared file merged into the untracked live file) ---------
#
# Three-way merge of base (the shared file as of the last sync), live and
# shared. Objects merge recursively, shared scalars win, and arrays become the
# shared entries followed by the live-only ones, so local additions survive.
# Whatever the base had and the shared file no longer has is removed from the
# live file too (a key the live file changed since is kept).

sync_settings_into() {
  local current merged base="$CLAUDE_SETTINGS_BASE"

  if [ ! -f "$CLAUDE_SETTINGS_SHARED" ]; then
    echo "Warning: Source file ${CLAUDE_SETTINGS_SHARED} not found" >&2
    return 1
  fi

  if [ ! -f "$CLAUDE_SETTINGS_TARGET" ]; then
    write_file_atomically "$CLAUDE_SETTINGS_TARGET" "$(cat "$CLAUDE_SETTINGS_SHARED")"
    cp "$CLAUDE_SETTINGS_SHARED" "$CLAUDE_SETTINGS_BASE"
    echo "✓ Created ${CLAUDE_SETTINGS_TARGET} from settings.shared.json"
    return 0
  fi

  # No record of the last sync: nothing is known to be removed
  [ -f "$base" ] || base="$CLAUDE_SETTINGS_SHARED"

  current="$(jq . "$CLAUDE_SETTINGS_TARGET")" || return 1
  merged="$(jq -n --slurpfile base "$base" --slurpfile live "$CLAUDE_SETTINGS_TARGET" --slurpfile shared "$CLAUDE_SETTINGS_SHARED" '
    def uniq: reduce .[] as $x ([]; if index([$x]) then . else . + [$x] end);
    def merge($b; $l; $s):
      if ($l | type) == "object" and ($s | type) == "object" then
        (if ($b | type) == "object" then $b else {} end) as $b
        | reduce ((($l | keys_unsorted) + ($s | keys_unsorted)) | uniq)[] as $k ({};
            if $s | has($k) then
              .[$k] = if $l | has($k) then merge($b[$k]; $l[$k]; $s[$k]) else $s[$k] end
            elif ($b | has($k)) | not then .[$k] = $l[$k]
            else
              # removed from the shared file: keep only what the live file added
              ($l[$k] | type) as $t
              | if ($t == "object" or $t == "array") and ($b[$k] | type) == $t then
                  merge($b[$k]; $l[$k]; if $t == "object" then {} else [] end) as $rest
                  | if ($rest | length) > 0 then .[$k] = $rest else . end
                elif $l[$k] == $b[$k] then .
                else .[$k] = $l[$k] end
            end)
      elif ($l | type) == "array" and ($s | type) == "array" then
        ($s + ($l - (if ($b | type) == "array" then $b else [] end))) | uniq
      else $s end;
    merge($base[0]; $live[0]; $shared[0])')" || return 1

  if [ "$merged" != "$current" ]; then
    cp "$CLAUDE_SETTINGS_TARGET" "${CLAUDE_SETTINGS_TARGET}.bak"
    write_file_atomically "$CLAUDE_SETTINGS_TARGET" "$merged"
    echo "✓ Merged settings.shared.json into ${CLAUDE_SETTINGS_TARGET} (previous copy: settings.json.bak)"
  fi

  cmp -s "$CLAUDE_SETTINGS_SHARED" "$CLAUDE_SETTINGS_BASE" || cp "$CLAUDE_SETTINGS_SHARED" "$CLAUDE_SETTINGS_BASE"
}

# --- Skills (npx skills) and plugins (claude plugin) ---------------------------

sync_skills() {
  local entry
  for entry in "${SKILLS[@]}"; do
    [ -d "${CLAUDE_DIR}/skills/${entry##*:}" ] ||
      npx -y skills add -g -y "${entry%%:*}" -s "${entry##*:}" -a claude-code
  done
  npx -y skills update -g -y
}

# Not in SKILLS: these need the repo's shared kit/ folder next to them.
# New skills load in every session until added to skillOverrides in settings.shared.json.
sync_animation_skills() {
  local before
  if [ -d "$ANIMATION_SKILLS_DIR" ]; then
    before="$(git -C "$ANIMATION_SKILLS_DIR" rev-parse HEAD)"
    git -C "$ANIMATION_SKILLS_DIR" pull --ff-only --quiet || return 1
    [ "$before" != "$(git -C "$ANIMATION_SKILLS_DIR" rev-parse HEAD)" ] || return 0
  else
    git clone https://github.com/artemnovitckii/claude-animation-skills.git "$ANIMATION_SKILLS_DIR" || return 1
  fi
  "${ANIMATION_SKILLS_DIR}/install.sh"
}

sync_plugins() {
  local installed plugin
  installed="$(claude plugin list --json | jq -r '.[].id')"
  for plugin in $(jq -r '.enabledPlugins // {} | to_entries[] | select(.value) | .key' "$CLAUDE_SETTINGS_TARGET"); do
    grep -qxF "$plugin" <<<"$installed" || claude plugin install "$plugin"
  done
}

record_last_sync() {
  mkdir -p "$(dirname "$LAST_SYNC_FILE")"
  date >"$LAST_SYNC_FILE"
}

main() {
  require_commands jq npx claude || exit 1

  # A failed step is reported but does not stop the others
  sync_all_mcp_servers || true
  sync_settings_into || true
  sync_skills || echo "Warning: skills sync failed" >&2
  sync_animation_skills || echo "Warning: animation skills sync failed" >&2
  sync_plugins || echo "Warning: plugins sync failed" >&2
  record_last_sync
}

[ "${BASH_SOURCE[0]}" != "$0" ] || main
