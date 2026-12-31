.DEFAULT_GOAL := help

SWIFT_PATHS := Sources Tests
WARN_FLAGS := -Xswiftc -warnings-as-errors
# The bundle identifier of the app that `make app` builds (Resources/Info.plist).
BUNDLE_ID := io.github.hanaasagi.snapflare

.PHONY: help build build-release test run app install dmg lint format check clean \
	reset-permission reset-guide reset-all bump release test-release

help:
	@printf '%s\n' \
		'make build            Build (warnings = errors)' \
		'make build-release    Build the release configuration (warnings = errors)' \
		'make test             Run all tests (warnings = errors)' \
		'make run              Run SnapFlare' \
		'make app              Build and sign .build/app/SnapFlare.app' \
		'make install          Build, sign and copy the app to /Applications (INSTALL_DIR=... changes it)' \
		'make dmg              Build the release app and make the installer disk image in .build/dmg' \
		'make lint             Check Swift style without modifying files' \
		'make format           Format Swift sources in place' \
		'make check            Run lint, both builds, and tests' \
		'make clean            Remove SwiftPM build artifacts' \
		'make reset-permission Take the Screen Recording permission back from the app (tccutil)' \
		'make reset-guide      Make the app forget it showed the permission guide (defaults delete)' \
		'make reset-all        Full factory reset of everything the app keeps for this user (quit first)' \
		'make bump -- --minor  Bump the version (major/minor/patch/build/X.Y.Z), commit and tag; --dry-run to preview' \
		'make release -- --patch  Bump, package, push master and tag, publish on GitHub and verify downloads' \
		'make release -- 1.1.0 --dry-run  Preview locally; use --draft to push but stop before publication' \
		'make release -- --resume  Continue from the annotated version tag at HEAD' \
		'make test-release     Exercise release automation offline in temporary repositories'

build:
	swift build $(WARN_FLAGS)

# The release configuration drops the dev-only diagnostic logs (ADR-011); compiling it here
# keeps the code under `#if DEBUG` and the optimized build warning-free.
build-release:
	swift build -c release $(WARN_FLAGS)

test:
	swift test $(WARN_FLAGS)

run:
	swift run SnapFlare

app:
	scripts/build.sh

# Builds the app, then replaces the copy in INSTALL_DIR (default /Applications) with it.
# CONFIG=release selects the release build, as for `make app`.
install: app
	scripts/install.sh

# Builds the app (the release configuration unless CONFIG says another), then makes the installer
# disk image .build/dmg/SnapFlare-<version>.dmg from it and reads the image back (F-016). It needs
# `uv`, which fetches dmgbuild for the run. Like `make app`, it replaces .build/app.
dmg:
	CONFIG="$${CONFIG:-release}" scripts/build.sh
	scripts/make-dmg.sh

lint:
	swift format lint --strict --recursive --configuration .swift-format $(SWIFT_PATHS)

format:
	swift format format --in-place --recursive --configuration .swift-format $(SWIFT_PATHS)

check: lint build build-release test

clean:
	swift package clean

# For trying the first run again on this Mac (F-017). Both change what this Mac keeps for the app
# that `make app` builds, and nothing else; quit SnapFlare first, and run both with
# `make reset-permission reset-guide`.
#
# Takes the Screen Recording permission back: SnapFlare is off the list in System Settings, and
# asks again as it did the first time.
reset-permission:
	tccutil reset ScreenCapture $(BUNDLE_ID)

# Makes the app forget that it showed the permission guide, so that the guide opens by itself at
# the next start. There is nothing to forget until the guide has been shown once.
reset-guide:
	defaults delete $(BUNDLE_ID) permissionGuideShown || echo 'permissionGuideShown was not set: nothing to forget'

# Full factory reset (the user runs it; quit SnapFlare first). Removes everything the app keeps for
# this user — the whole preferences domain (including settings.schemaVersion and permissionGuideShown),
# the recent screenshots' private copies and the instance lock, the window state, the caches, the
# drag-out folder, and the Screen Recording permission. It never touches the screenshot files the
# user saved, and does not remove the installed app. Supersedes reset-permission and reset-guide.
reset-all:
	scripts/reset-all.sh

# `make bump -- --minor` forwards the flags after `--` to scripts/bump-version.sh. The extra goals
# (e.g. --minor, --dry-run) are declared as no-ops so make does not try to build them; the `--` ends
# make's own options, so the flags reach the script. An explicit release step: bump, then `make dmg`.
ifneq (,$(filter bump,$(MAKECMDGOALS)))
  BUMP_ARGS := $(filter-out bump,$(MAKECMDGOALS))
  $(foreach arg,$(BUMP_ARGS),$(eval $(arg):;@:))
endif
bump:
	@scripts/bump-version.sh $(BUMP_ARGS)

# As with bump, make treats the arguments after -- as additional targets.
ifeq ($(firstword $(MAKECMDGOALS)),release)
  export RELEASE_ARGS := $(wordlist 2,$(words $(MAKECMDGOALS)),$(MAKECMDGOALS))
  ifneq ($(strip $(RELEASE_ARGS)),)
    $(RELEASE_ARGS): ; @:
  endif
endif
release:
	@python3 scripts/release.py

test-release:
	@python3 scripts/tests/test_release.py
