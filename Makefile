APP_NAME     := Crackinate
CLI_NAME     := CrackinateCLI
BUILD_DIR    := .build
# Builds for the Mac you're on. Override with: make app BUILD_ARCH=x86_64
BUILD_ARCH   ?= $(shell uname -m)
# Ask SwiftPM where products go: the folder differs between Swift versions
bin_path      = $(shell swift build -c $(1) --arch $(BUILD_ARCH) --show-bin-path)
RELEASE_DIR  := $(BUILD_DIR)/release
APP_BUNDLE   := $(RELEASE_DIR)/$(APP_NAME).app
MACOS_DIR    := $(APP_BUNDLE)/Contents/MacOS
# "-" is an ad-hoc signature. Set to a Developer ID to sign for distribution.
SIGN_ID      ?= -

.PHONY: all build release app clean run test open install-cli

all: app

# Debug build (fast, no optimization)
build:
	swift build -c debug --arch $(BUILD_ARCH)

# Release build (optimized)
release:
	swift build -c release --arch $(BUILD_ARCH)

# Create and sign the .app bundle, with the CLI inside
app: release
	@rm -rf $(APP_BUNDLE)
	@mkdir -p $(MACOS_DIR)
	@cp "$(call bin_path,release)/$(APP_NAME)" "$(call bin_path,release)/$(CLI_NAME)" $(MACOS_DIR)/
	@cp Crackinate/Info.plist $(APP_BUNDLE)/Contents/Info.plist
	@codesign --force --sign "$(SIGN_ID)" $(MACOS_DIR)/$(CLI_NAME)
	@codesign --force --sign "$(SIGN_ID)" $(APP_BUNDLE)
	@codesign --verify --strict $(APP_BUNDLE)
	@echo "✅ $(APP_BUNDLE)"

# Run debug build
run: build
	"$(call bin_path,debug)/$(APP_NAME)"

# Tests use fakes: they never change sleep settings, sudoers or LaunchAgents
test:
	swift test

# Install CLI to /usr/local/bin as 'crackinate'
install-cli: app
	sudo mkdir -p /usr/local/bin
	sudo install -m 755 $(MACOS_DIR)/$(CLI_NAME) /usr/local/bin/crackinate

# Open release app
open: app
	open $(APP_BUNDLE)

clean:
	rm -rf $(BUILD_DIR)
