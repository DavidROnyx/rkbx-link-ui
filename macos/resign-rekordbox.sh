#!/bin/zsh
set -euo pipefail

# This file is only the native authorization bridge. All signing operations
# remain in the repository's original resign_rekordbox.sh script.
SCRIPT_DIR="${0:A:h}"
PROJECT_SCRIPT="$SCRIPT_DIR/../resign_rekordbox.sh"
BUNDLED_SCRIPT="$SCRIPT_DIR/resign_rekordbox-original.sh"

if [[ -f "$PROJECT_SCRIPT" ]]; then
    SIGNING_SCRIPT="${PROJECT_SCRIPT:A}"
elif [[ -f "$BUNDLED_SCRIPT" ]]; then
    SIGNING_SCRIPT="${BUNDLED_SCRIPT:A}"
else
    echo "The original resign_rekordbox.sh script could not be found" >&2
    exit 4
fi

/usr/bin/osascript - "$SIGNING_SCRIPT" <<'APPLESCRIPT'
on run argv
    set signingScript to item 1 of argv
    do shell script "/bin/bash " & quoted form of signingScript & " --non-interactive" with administrator privileges
end run
APPLESCRIPT
