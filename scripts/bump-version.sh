#!/usr/bin/env bash
# Bumps SnapFlare's version in Resources/Info.plist, then commits and tags the bump.
#
#   make bump -- --minor        0.1.0 -> 0.2.0, build resets to 1
#   make bump -- --major        0.1.0 -> 1.0.0, build 1
#   make bump -- --patch        0.1.0 -> 0.1.1, build 1
#   make bump -- --build        same version, build +1
#   make bump -- 1.2.3          set the product version, build 1
#   make bump -- --minor --dry-run   dry run: print what would happen, write nothing
#
# The product version is three integers (no alpha/beta suffix, matching CFBundleShortVersionString's
# format); the build number is a positive integer that resets to 1 for each new product version and
# increments for each new build of the same version. Downgrades are refused, always.
#
# The bump is an explicit release step, separate from building: run it, then `make dmg`. It commits
# only Info.plist with a conventional message and an annotated tag vX.Y.Z+N (one tag per build); it
# never pushes. Local builds and tests never call this.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLIST="$ROOT/Resources/Info.plist"
DRY="${DRY:-0}"

fail() {
    echo "error: $*" >&2
    exit 1
}

usage() {
    sed -n '2,16p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

[[ -f "$PLIST" ]] || fail "no Info.plist at $PLIST"

current_version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$PLIST")"
current_build="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$PLIST")"
[[ "$current_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] ||
    fail "the current version '$current_version' is not three integers"
[[ "$current_build" =~ ^[0-9]+$ ]] || fail "the current build '$current_build' is not an integer"

# --- what to do ------------------------------------------------------------------------------
mode=""
explicit=""
print_tag=0
for arg in "$@"; do
    case "$arg" in
        --major | --minor | --patch | --build)
            [[ -z "$mode" && -z "$explicit" ]] || fail "give exactly one bump mode or version"
            mode="$arg"
            ;;
        --dry-run) DRY=1 ;;
        --print-tag) print_tag=1 ;;
        -h | --help)
            usage
            exit 0
            ;;
        *)
            [[ -z "$mode" && -z "$explicit" ]] || fail "give exactly one bump mode or version"
            explicit="$arg"
            ;;
    esac
done
[[ -n "$mode" || -n "$explicit" ]] || {
    usage >&2
    fail "nothing to do: give --major/--minor/--patch/--build or a version like 1.2.3"
}

IFS='.' read -r maj min pat <<< "$current_version"
new_build=1
case "$mode" in
    --major) new_version="$((maj + 1)).0.0" ;;
    --minor) new_version="$maj.$((min + 1)).0" ;;
    --patch) new_version="$maj.$min.$((pat + 1))" ;;
    --build)
        new_version="$current_version"
        new_build="$((current_build + 1))"
        ;;
    "")
        [[ "$explicit" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] ||
            fail "'$explicit' is not three integers like 1.2.3 (alpha/beta suffixes are not supported)"
        new_version="$explicit"
        ;;
esac

# --- refuse downgrades -----------------------------------------------------------------------
# version_cmp echoes -1 / 0 / 1 for a < b / a == b / a > b, comparing the three integers in order.
version_cmp() {
    local IFS='.'
    local a=($1) b=($2)
    local i
    for i in 0 1 2; do
        local x=${a[i]:-0} y=${b[i]:-0}
        if ((x < y)); then
            echo -1
            return
        fi
        if ((x > y)); then
            echo 1
            return
        fi
    done
    echo 0
}

cmp="$(version_cmp "$new_version" "$current_version")"
[[ "$cmp" != "-1" ]] || fail "refusing downgrade: $new_version is older than $current_version"
if [[ "$mode" != "--build" && "$cmp" == "0" ]]; then
    fail "the version is unchanged ($new_version); use --build to bump the build number"
fi

tag="v$new_version+$new_build"
# Give the release preflight the same version calculation without parsing progress messages.
if [[ "$print_tag" == 1 ]]; then
    printf '%s\n' "$tag"
    exit 0
fi
subject="$new_version"
[[ "$mode" != "--build" ]] || subject="$new_version (build $new_build)"
message="chore(release): $subject"

# --- dry run ---------------------------------------------------------------------------------
if [[ "$DRY" == "1" ]]; then
    echo "[dry-run] $current_version ($current_build) -> $new_version ($new_build)"
    echo "[dry-run] would commit: $message"
    echo "[dry-run] would tag:    $tag"
    exit 0
fi

# --- write, commit, tag ----------------------------------------------------------------------
if git -C "$ROOT" rev-parse -q --verify "refs/tags/$tag" > /dev/null 2>&1; then
    fail "tag $tag already exists"
fi

/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $new_version" "$PLIST"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $new_build" "$PLIST"
plutil -lint "$PLIST" > /dev/null

# Only Info.plist goes into the bump commit, whatever else is staged or modified.
git -C "$ROOT" commit -q -m "$message" -- Resources/Info.plist
git -C "$ROOT" tag -a "$tag" -m "SnapFlare $new_version ($new_build)"

echo "Bumped $current_version ($current_build) -> $new_version ($new_build)"
echo "Committed and tagged $tag (not pushed). Now run: make dmg"
