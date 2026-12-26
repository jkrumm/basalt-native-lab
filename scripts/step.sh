#!/usr/bin/env bash
# step.sh <step> <target>: `make <target>` as the project.yaml step <step> where there is a factory, so a step host may
# take it; else (CI, a checkout without it) here. The label and the bare `make <target>` are what make it that step.
set -euo pipefail
step="${1:?usage: step.sh <step> <target>}"
target="${2:?usage: step.sh <step> <target>}"
if command -v factory >/dev/null 2>&1; then exec factory slot run --name "basalt-native-lab $step" -- make "$target"; fi
exec make --no-print-directory "$target"
