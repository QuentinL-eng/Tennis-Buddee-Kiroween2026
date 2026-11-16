#!/bin/sh
# Run each custom agent once from the Kiro CLI and keep its output as evidence (kiro-workflow KW-5).
# Needs `kiro-cli login` first. Run from the repo root:  sh tools/kiro/run_agents.sh [agent ...]
# No --trust-tools: each agent's own permissions.rules decide what it may run; anything else is refused.
set -u
cd "$(dirname "$0")/../.." || exit 1
out=docs/kiro/evidence
mkdir -p "$out"

prompt_for() {
  case "$1" in
    firmware-reviewer) echo "Review the uncommitted firmware changes: git diff HEAD -- firmware/components firmware/main. Apply your five rules." ;;
    fixture-curator)   echo "Audit every fixture in fixtures/ against its manifest and the gyro x0.5 rule." ;;
    eval-runner)       echo "Run the coach eval and report the scores." ;;
    *) return 1 ;;
  esac
}

[ $# -gt 0 ] || set -- firmware-reviewer fixture-curator eval-runner
status=0
for agent in "$@"; do
  p=$(prompt_for "$agent") || { echo "unknown agent $agent" >&2; status=1; continue; }
  f="$out/agent-$agent.md"
  {
    echo "# $agent: one CLI run"
    echo
    echo "- date: $(date '+%Y-%m-%d %H:%M %Z')"
    echo "- cli: $(kiro-cli --version 2>&1)"
    echo "- validate: $(kiro-cli agent validate --path .kiro/agents/$agent.md 2>&1 | tr '\n' ' ')"
    echo "- command: \`kiro-cli chat --agent $agent --no-interactive \"$p\"\`"
    echo
    echo '```text'
    kiro-cli chat --agent "$agent" --no-interactive "$p" 2>&1
    echo "exit $?"
    echo '```'
  } > "$f"
  echo "wrote $f"
done
exit $status
