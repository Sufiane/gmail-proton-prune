#!/bin/zsh
# Run by launchd (see install-schedule.sh): starts Bridge, runs --apply --yes, notifies.
set -u

REPO_DIR="${0:A:h:h}"
NODE_BIN="${NODE_BIN:-$(command -v node)}"
BRIDGE_APP="Proton Mail Bridge"
BRIDGE_PORT="${PROTON_BRIDGE_PORT:-1143}"
ATTEMPTS=4
PRUNE_ARGS=(${=PRUNE_ARGS:---apply --yes})
RETRY_DELAY_SECONDS=300

notify() {
  osascript -e "display notification \"$1\" with title \"gmail-proton-prune\""
}

# Banners vanish unseen; a failure needs a dialog that stays until dismissed.
# Blocks on purpose: launchd kills a job's leftover background processes when it exits.
alert_failure() {
  osascript \
    -e 'on run argv' \
    -e 'display alert "gmail-proton-prune: nothing was deleted" message (item 1 of argv) as critical' \
    -e 'end run' \
    "$1" >/dev/null 2>&1
}

echo "=== $(date) ==="

started_bridge=0

if ! pgrep -fq "$BRIDGE_APP"; then
  open -gja "$BRIDGE_APP"
  started_bridge=1
fi

for _ in {1..60}; do
  nc -z 127.0.0.1 "$BRIDGE_PORT" 2>/dev/null && break
  sleep 5
done

if ! nc -z 127.0.0.1 "$BRIDGE_PORT" 2>/dev/null; then
  echo "bridge_not_listening"
  alert_failure "Bridge did not start. See ~/Library/Logs/gmail-proton-prune.log"
  exit 1
fi

# Bridge needs time to catch up after launch; the CLI aborts on a partial sync, so retry.
[[ $started_bridge -eq 1 ]] && sleep "$RETRY_DELAY_SECONDS"

# zsh reserves $status, hence exit_code.
exit_code=1

for attempt in {1..$ATTEMPTS}; do
  output=$(cd "$REPO_DIR" && "$NODE_BIN" --env-file=.env src/cli.ts "${PRUNE_ARGS[@]}" 2>&1)
  exit_code=$?
  echo "$output"

  [[ $exit_code -eq 0 ]] && break

  # 2 = flagged_ratio_exceeded (see src/cli.ts): deterministic, retrying won't change it.
  if [[ $exit_code -eq 2 ]]; then
    echo "flagged ratio exceeded, not retrying"
    break
  fi

  echo "attempt $attempt failed (exit $exit_code)"
  [[ $attempt -lt $ATTEMPTS ]] && sleep "$RETRY_DELAY_SECONDS"
done

[[ $started_bridge -eq 1 ]] && osascript -e "quit app \"$BRIDGE_APP\""

if [[ $exit_code -eq 0 ]]; then
  summary=$(echo "$output" | grep -E '^(Gmail vs Proton:|Done:)' | tr '\n' ' ')
  notify "${summary:-Run finished.}"
else
  alert_failure "$(echo "$output" | tail -3 | tr '\n' ' ')

See ~/Library/Logs/gmail-proton-prune.log"
fi

exit $exit_code
