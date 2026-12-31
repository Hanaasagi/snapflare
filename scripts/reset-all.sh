#!/usr/bin/env bash
# Full factory reset of what SnapFlare keeps for this user, so the next start is like a fresh
# install. The user runs it (`make reset-all`); it composes what reset-permission and reset-guide
# do and adds the rest.
#
#   make reset-all
#
# It removes the app's OWN data only: the preferences (every key, including settings.schemaVersion
# and permissionGuideShown), the recent screenshots' private copies and the instance lock in
# Application Support, the window state, the caches, the drag-out temporary folder, and the Screen
# Recording permission. It NEVER touches the screenshot files the user saved (Desktop or a folder
# they chose) — those are the user's, not the app's.
#
# Quit SnapFlare first: a running copy would write its preferences back on quit and hold the lock.
# The script does not start or quit the app, and does not remove the installed app itself.
set -euo pipefail

BUNDLE_ID="io.github.hanaasagi.snapflare"
LIBRARY="$HOME/Library"

fail() {
    echo "error: $*" >&2
    exit 1
}

# A running copy would rewrite the defaults on quit, undoing the reset.
if pgrep -x SnapFlare > /dev/null 2>&1; then
    fail "SnapFlare is running. Quit it first (Settings, General, Quit), then run this again."
fi

removed=0
remove() { # remove <path>
    if [[ -e "$1" ]]; then
        rm -rf "$1"
        echo "removed $1"
        removed=1
    fi
}

# 1. The whole preferences domain: shortcuts, save folder, retention, editor memory, the language,
#    the permission-guide flag and the settings version marker.
if defaults delete "$BUNDLE_ID" > /dev/null 2>&1; then
    echo "removed the preferences domain $BUNDLE_ID"
    removed=1
else
    echo "no preferences domain $BUNDLE_ID: nothing to forget"
fi

# 2. Application Support: the recent screenshots' private copies (Recents) and the instance lock.
remove "$LIBRARY/Application Support/$BUNDLE_ID"
# 3. The window state macOS keeps for the app.
remove "$LIBRARY/Saved Application State/$BUNDLE_ID.savedState"
# 4. Caches.
remove "$LIBRARY/Caches/$BUNDLE_ID"
# 5. The drag-out temporary folder (already emptied at each start; removed here for completeness).
remove "${TMPDIR:-/tmp}/$BUNDLE_ID.drag-out"

# 6. The Screen Recording permission, so the app asks again as it did the first time.
tccutil reset ScreenCapture "$BUNDLE_ID" || echo "could not reset the Screen Recording permission"

if [[ "$removed" == 0 ]]; then
    echo "SnapFlare already has no data for this user."
else
    echo "SnapFlare is reset. The next start is like a fresh install."
fi
