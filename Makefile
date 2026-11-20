.DEFAULT_GOAL := help

SWIFT_PATHS := Sources Tests
WARN_FLAGS := -Xswiftc -warnings-as-errors

.PHONY: help build test run app lint format check clean

help:
	@printf '%s\n' \
		'make build         Build (warnings = errors)' \
		'make test          Run all tests (warnings = errors)' \
		'make run           Run SnapFlare' \
		'make app           Build and sign .build/app/SnapFlare.app' \
		'make lint          Check Swift style without modifying files' \
		'make format        Format Swift sources in place' \
		'make check         Run lint, build, and tests' \
		'make clean         Remove SwiftPM build artifacts'

build:
	swift build $(WARN_FLAGS)

test:
	swift test $(WARN_FLAGS)

run:
	swift run SnapFlare

app:
	scripts/build.sh

lint:
	swift format lint --strict --recursive --configuration .swift-format $(SWIFT_PATHS)

format:
	swift format format --in-place --recursive --configuration .swift-format $(SWIFT_PATHS)

check: lint build test

clean:
	swift package clean
