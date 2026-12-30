#!/bin/zsh
# Builds NotchOS, installs it in /Applications, opens it and registers it to open at login.
set -euo pipefail
ROOT="${0:A:h:h}"
"$ROOT/scripts/build-app.sh"
pkill -x NotchOS 2>/dev/null || true
sleep 0.5
ditto "$ROOT/build/NotchOS.app" /Applications/NotchOS.app
open -a /Applications/NotchOS.app --args --register-login-item
echo "Installed /Applications/NotchOS.app"
