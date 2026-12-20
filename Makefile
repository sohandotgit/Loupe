# Day-to-day commands. CI runs the same targets.
PACKAGE := Packages/PilcrowKit
SWIFT_SOURCES := Pilcrow PilcrowTests PilcrowUITests $(PACKAGE)/Sources $(PACKAGE)/Tests $(PACKAGE)/Package.swift
XCODEBUILD := xcodebuild -project Pilcrow.xcodeproj -scheme Pilcrow -destination 'platform=macOS'
# Unsigned CI builds; local Xcode builds sign as usual.
CI_SIGNING := CODE_SIGNING_ALLOWED=NO

.PHONY: setup format format-check lint test test-packages test-app build

setup: ## Install the git hooks
	git config core.hooksPath .githooks
	@command -v swiftlint > /dev/null || echo "SwiftLint is not installed: brew install swiftlint"

format: ## Format all Swift files in place
	xcrun swift-format format --in-place --recursive --parallel $(SWIFT_SOURCES)

format-check: ## Fail if any file is not formatted
	xcrun swift-format lint --strict --recursive --parallel $(SWIFT_SOURCES)

lint: ## Run SwiftLint
	swiftlint lint --strict --quiet

test: test-packages test-app

test-packages: ## Build every PilcrowKit module and run its tests
	swift test --package-path $(PACKAGE) --explicit-target-dependency-import-check error

build: ## Build the app
	set -o pipefail && $(XCODEBUILD) build $(CI_SIGNING) | xcbeautify

test-app: ## Build the app and run its unit tests
	set -o pipefail && $(XCODEBUILD) test $(CI_SIGNING) | xcbeautify
