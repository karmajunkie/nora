#!/usr/bin/env bash
set -euo pipefail

while true; do
  echo "starting loop iteration"
  output=$(cat PROMPT.md | claude --dangerously-skip-permissions -p)
  echo "$output"
  if [[ "$output" == *"No work to be done"* ]]; then
    echo "No work to be done. Exiting."
    break
  fi
  echo "loop iteration complete"
done
