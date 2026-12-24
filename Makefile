APP_NAME = DivanMode
APP_BUNDLE = $(APP_NAME).app
INSTALL_DIR = /Applications

.PHONY: build test check clean app install-app bump-version

build:
	swift build -c release

test:
	swift test

# Gamepad files and example profiles (what CI runs on a pull request)
check:
	python3 Scripts/check-configs.py

clean:
	swift package clean
	rm -rf $(APP_BUNDLE)

# Build a proper .app bundle for the menu bar app
app: build
	@echo "Assembling $(APP_BUNDLE)..."
	Scripts/bundle-app.sh .build/release/DivanModeApp $(APP_BUNDLE)
	@# Code sign (ad-hoc for local use, replace with identity for distribution)
	codesign --force --sign - --entitlements Distribution/Entitlements/DivanMode.entitlements $(APP_BUNDLE)
	@echo "Built $(APP_BUNDLE) — open it or drag to /Applications"

# Install the .app to /Applications
install-app: app
	rm -rf $(INSTALL_DIR)/$(APP_BUNDLE)
	cp -R $(APP_BUNDLE) $(INSTALL_DIR)/
	@echo "Installed to $(INSTALL_DIR)/$(APP_BUNDLE)"

# Bump version: make bump-version V=0.2.0
bump-version:
ifndef V
	$(error Usage: make bump-version V=x.y.z)
endif
	@echo "Bumping version to $(V)..."
	sed -i '' 's|static let current = ".*"|static let current = "$(V)"|' Sources/DivanModeCore/Version.swift
	sed -i '' 's|<string>[0-9]*\.[0-9]*\.[0-9]*</string>|<string>$(V)</string>|' Distribution/Info.plist
	@echo "Updated Version.swift and Info.plist to $(V)"
