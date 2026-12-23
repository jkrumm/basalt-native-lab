#!/usr/bin/env bash
# The body of the com.jkrumm.basalt-native-lab-outbox LaunchAgent (every 600 s, main checkout): drop the build output of
# idle worktrees, then push what waits for the MacBook. A failed prune never holds back the delivery.
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
"$here/prune-build.sh" || echo "outbox-job: prune-build failed" >&2
exec "$here/mac-deploy.sh" flush
