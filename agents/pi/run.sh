#!/bin/bash
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
problem="$1"
model="$2"
thinking="${3:-}"

pi=/opt/pi/pi/pi
logs=/logs/pi
mkdir -p "$logs"

export PI_SKIP_VERSION_CHECK=1
export PI_TELEMETRY=0

gateway="${MODEL_GATEWAY_URL:-}"
gateway="${gateway%/}"
if [ -n "$gateway" ] && [ -n "${MODEL_GATEWAY_API_KEY:-}" ]; then
  provider="${model%%/*}"
  case "$provider" in
    anthropic) base="$gateway/passthrough/anthropic" ;;
    openai) base="$gateway/passthrough/openai/v1" ;;
    google) base="$gateway/passthrough/google/v1beta" ;;
    openrouter) base="$gateway/passthrough/openrouter/api/v1" ;;
    *) base="" ;;
  esac
  if [ -n "$base" ]; then
    PI_CODING_AGENT_DIR="$(mktemp -d)" || exit 1
    export PI_CODING_AGENT_DIR
    /opt/pi/jq -n --arg provider "$provider" --arg base "$base" \
      '{providers: {($provider): {baseUrl: $base, apiKey: "$MODEL_GATEWAY_API_KEY"}}}' \
      > "$PI_CODING_AGENT_DIR/models.json" || exit 1
  fi
fi

if [[ $model == */* ]]; then
  args=(-p --provider "${model%%/*}" --model "${model#*/}")
else
  args=(-p --model "$model")
fi
if [ -n "$thinking" ]; then
  args+=(--thinking "$thinking")
fi
args+=(--session-dir "$logs/sessions" --no-approve "@$problem")

"$pi" "${args[@]}" > "$logs/final_message.txt" 2> "$logs/stderr.log" < /dev/null
rc=$?

JQ=/opt/pi/jq exec bash "$here/finish.sh" "$logs/sessions" "$rc" "$here/upstream.json" "$logs"
