#!/bin/zsh
# Run by launchd (see install-schedule.sh): starts Bridge, runs --apply --yes, notifies.
set -u

REPO_DIR="${0:A:h:h}"
NODE_BIN="${NODE_BIN:-$(command -v node)}"
BRIDGE_APP="Proton Mail Bridge"
BRIDGE_PORT="${PROTON_BRIDGE_PORT:-1143}"
ATTEMPTS=4
RETRY_DELAY_SECONDS=300

notify() {
  osascript -e "display notification \"$1\" with title \"gmail-proton-prune\""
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
  notify "Bridge did not start, nothing pruned."
  exit 1
fi

# Bridge needs time to catch up after launch; the CLI aborts on a partial sync, so retry.
[[ $started_bridge -eq 1 ]] && sleep "$RETRY_DELAY_SECONDS"

status=1

for attempt in {1..$ATTEMPTS}; do
  output=$(cd "$REPO_DIR" && "$NODE_BIN" --env-file=.env src/cli.ts --apply --yes 2>&1)
  status=$?
  echo "$output"

  [[ $status -eq 0 ]] && break

  echo "attempt $attempt failed (exit $status)"
  [[ $attempt -lt $ATTEMPTS ]] && sleep "$RETRY_DELAY_SECONDS"
done

[[ $started_bridge -eq 1 ]] && osascript -e "quit app \"$BRIDGE_APP\""

if [[ $status -eq 0 ]]; then
  summary=$(echo "$output" | grep -E '^(Done:|Scanned )' | tail -1)
  notify "${summary:-Run finished.}"
else
  notify "Failed: $(echo "$output" | tail -1). See ~/Library/Logs/gmail-proton-prune.log"
fi

exit $status
