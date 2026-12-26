#!/usr/bin/env bash
# step.sh <step> <target>: `make <target>` in a test slot of its own where there is a factory, else (CI, a checkout without
# it) here. Where project.yaml declares <step> with that target, the label and the bare `make <target>` make it that step,
# which a step host may take; an undeclared one stays on the dev host.
set -euo pipefail
step="${1:?usage: step.sh <step> <target>}"
target="${2:?usage: step.sh <step> <target>}"
if command -v factory >/dev/null 2>&1; then exec factory slot run --name "basalt-native-lab $step" -- make "$target"; fi
exec make --no-print-directory "$target"
