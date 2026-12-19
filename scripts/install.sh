#!/usr/bin/env bash
# Copies SnapFlare.app, as scripts/build.sh built it, to the Applications folder, so that SnapFlare
# opens from Spotlight and Finder like any other app. `make install` builds first and then runs this.
#
#   make install                                  debug build, installed in /Applications
#   CONFIG=release make install                   release build
#   INSTALL_DIR="$HOME/Applications" make install install for this user only
#
# The copy that is already there is replaced. macOS ties the Screen Recording permission to the
# bundle identifier and the code-signing identity, not to the place of the app, so the permission
# stays as long as the app is signed with the same identity as before (see scripts/build.sh).
#
# The script does not start or quit SnapFlare. It stops when the copy it would replace is running,
# and it warns about other copies: Spotlight, Launch Services and the Screen Recording list may use
# any of them.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="SnapFlare.app"
SOURCE="$ROOT/.build/app/$APP_NAME"
INSTALL_DIR="${INSTALL_DIR:-/Applications}"

fail() {
    echo "error: $*" >&2
    exit 1
}

[[ -d "$SOURCE" ]] || fail "$SOURCE does not exist. Run \`make app\` first (\`make install\` does)."
codesign --verify --deep --strict "$SOURCE" ||
    fail "$SOURCE is not a complete signed app. Run \`make app\` again."

# The places that are compared below are compared by their real paths, as a path can be written in
# more than one way (/tmp is /private/tmp, and a folder can be reached through a link).
SOURCE_REAL="$(cd "$SOURCE" && pwd -P)"
PLIST="$SOURCE/Contents/Info.plist"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$PLIST")"
EXECUTABLE="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$PLIST")"

mkdir -p "$INSTALL_DIR" || fail "could not create $INSTALL_DIR."
INSTALL_DIR="$(cd "$INSTALL_DIR" && pwd -P)"
DEST="$INSTALL_DIR/$APP_NAME"
[[ -w "$INSTALL_DIR" ]] ||
    fail "$INSTALL_DIR is not writable for you. To install for this user only, use INSTALL_DIR=\"\$HOME/Applications\" make install."

# One line, "<pid> <path of the app>", for each running process that was started from inside an app
# with the executable of SnapFlare, wherever the app is.
running_copies() {
    ps -axo pid=,comm= | SUFFIX="/Contents/MacOS/$EXECUTABLE" awk '
        {
            pid = $1
            sub(/^ *[0-9]+ +/, "")
            cut = length($0) - length(ENVIRON["SUFFIX"])
            if (cut > 0 && substr($0, cut + 1) == ENVIRON["SUFFIX"]) print pid " " substr($0, 1, cut)
        }'
}

RUNNING_ELSEWHERE=""
while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    running_path="${line#* }"
    running_real="$(cd "$running_path" 2> /dev/null && pwd -P)" || running_real="$running_path"
    if [[ "$running_real" == "$DEST" ]]; then
        fail "SnapFlare is running from $DEST (pid ${line%% *}). Quit it first (Settings, General, Quit), then run this again."
    fi
    RUNNING_ELSEWHERE+="$line"$'\n'
done < <(running_copies)

# Stage the copy next to its place, so the old copy is not touched until the new one is whole.
STAGING="$INSTALL_DIR/.$APP_NAME.installing"
trap 'rm -rf "$STAGING"' EXIT
rm -rf "$STAGING"
ditto "$SOURCE" "$STAGING"
codesign --verify --deep --strict "$STAGING" || fail "the copy in $INSTALL_DIR is not a whole signed app."

rm -rf "$DEST" || fail "could not replace $DEST. Is it owned by another user?"
mv "$STAGING" "$DEST"
codesign --verify --deep --strict "$DEST"
# Lets Spotlight find the app at once. It does so by itself a little later, so a failure is no matter.
mdimport "$DEST" > /dev/null 2>&1 || true

echo "Installed: $DEST"
codesign -d -r- "$DEST" 2>&1 | sed -n 's/^[# ]*designated => /Designated requirement: /p'

# Other copies of the app that Spotlight knows. The built app in .build is not one to delete.
OTHER_COPIES=""
while IFS= read -r path; do
    [[ -n "$path" ]] || continue
    real="$(cd "$path" 2> /dev/null && pwd -P)" || real="$path"
    [[ "$real" != "$DEST" && "$real" != "$SOURCE_REAL" ]] || continue
    OTHER_COPIES+="  $path"$'\n'
done < <(mdfind "kMDItemCFBundleIdentifier == '$BUNDLE_ID'" 2> /dev/null || true)

if [[ -n "$OTHER_COPIES" ]]; then
    echo "warning: there are other copies of SnapFlare on this Mac. Delete the ones you do not use:" >&2
    printf '%s' "$OTHER_COPIES" >&2
fi
if [[ -n "$RUNNING_ELSEWHERE" ]]; then
    echo "warning: SnapFlare is running from a copy other than the one just installed. Only one copy runs at a time: if you open the installed one now, it shows a notice and quits. Quit the running copy first (open it again, then Settings, General, Quit), then open the installed one:" >&2
    while IFS= read -r line; do
        [[ -n "$line" ]] || continue
        echo "  ${line#* } (pid ${line%% *})" >&2
    done <<< "$RUNNING_ELSEWHERE"
fi
exit 0
