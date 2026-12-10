#!/bin/bash
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
problem="$1"
model="$2"
variant="${3:-}"

opencode=/opt/opencode/opencode
logs=/logs/opencode
mkdir -p "$logs"

export OPENCODE_DISABLE_AUTOUPDATE=1

gateway="${MODEL_GATEWAY_URL:-}"
gateway="${gateway%/}"
if [ -n "$gateway" ] && [ -n "${MODEL_GATEWAY_API_KEY:-}" ]; then
  provider="${model%%/*}"
  case "$provider" in
    anthropic) base="$gateway/passthrough/anthropic/v1" ;;
    openai) base="$gateway/passthrough/openai/v1" ;;
    google) base="$gateway/passthrough/google/v1beta" ;;
    openrouter) base="$gateway/passthrough/openrouter/api/v1" ;;
    *) base="" ;;
  esac
  if [ -n "$base" ]; then
    OPENCODE_CONFIG_CONTENT="$(/opt/opencode/jq -n \
      --arg provider "$provider" --arg model "$model" --arg base "$base" --arg key "$MODEL_GATEWAY_API_KEY" \
      '{small_model: $model, provider: {($provider): {options: {baseURL: $base, apiKey: $key}}}}')" || exit 1
    export OPENCODE_CONFIG_CONTENT
  fi
fi

args=(run -m "$model" --auto --format json --print-logs --log-level WARN)
if [ -n "$variant" ]; then
  args+=(--variant "$variant")
fi

"$opencode" "${args[@]}" > "$logs/events.jsonl" 2> "$logs/stderr.log" < "$problem"
rc=$?

session_id="$(/opt/opencode/jq -n -R -r 'first(inputs | fromjson? | objects | .sessionID | strings | select(test("^[A-Za-z0-9_][A-Za-z0-9_-]*$")))' "$logs/events.jsonl")" || session_id=""
if [ -n "$session_id" ]; then
  "$opencode" export "$session_id" > "$logs/session.json" 2>> "$logs/stderr.log" < /dev/null || rm -f "$logs/session.json"
fi

JQ=/opt/opencode/jq exec bash "$here/finish.sh" "$logs/events.jsonl" "$rc" "$here/upstream.json" "$logs"
