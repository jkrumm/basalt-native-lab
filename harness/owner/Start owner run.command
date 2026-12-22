#!/bin/bash
# Double-click in Finder. Runs the owner lane, then opens the landing page of the campaign.
kit="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
lab="${BASALT_LAB_HOME:-$HOME/BasaltLab}"
campaign="${1:-}"
if [ -z "$campaign" ]; then
  default="$(cat "$kit/campaign" 2>/dev/null)"
  printf 'Campaign%s: ' "${default:+ [$default]}"
  read -r campaign
  campaign="${campaign:-$default}"
fi
if "$kit/lab-owner-run" "$campaign"; then
  open "$lab/owner/$campaign/index.html"
else
  echo "The run did not finish. The message above says why."
fi
