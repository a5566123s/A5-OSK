APP = A5 OSK.app
BUILD = .build
STAGE = $(BUILD)/stage/$(APP)
PORTABLE = $(BUILD)/portable/$(APP)
UNIVERSAL = $(BUILD)/universal/$(APP)
SWIFTC = xcrun swiftc -module-cache-path $(BUILD)/modules -target $(shell uname -m)-apple-macos14.0
CORE = $(filter-out Sources/main.swift,$(wildcard Sources/*.swift))

.PHONY: all bundle portable-bundle portable universal release-app dmg setup-signing test-signing test
all: bundle
	/bin/bash Tools/signing.sh sign "$(STAGE)"
	ditto "$(STAGE)" "$(APP)"
	/bin/bash Tools/signing.sh verify "$(APP)"

bundle portable-bundle: $(BUILD)/A5OSK $(BUILD)/A5OSK.icns Info.plist LICENSE
	mkdir -p "$(STAGE)/Contents/MacOS" "$(STAGE)/Contents/Resources"
	cp Info.plist "$(STAGE)/Contents/"
	cp $(BUILD)/A5OSK.icns "$(STAGE)/Contents/Resources/"
	cp $(BUILD)/A5OSK "$(STAGE)/Contents/MacOS/A5 OSK"
	cp LICENSE "$(STAGE)/Contents/Resources/"

# Keep source builds apart from the maintainer's pinned local app.
portable-bundle: STAGE = $(PORTABLE)
portable: portable-bundle
	codesign --force --sign - --timestamp=none "$(PORTABLE)"
	codesign --verify --strict "$(PORTABLE)"

$(BUILD)/A5OSK-%: $(CORE) Sources/main.swift | $(BUILD)
	xcrun swiftc -module-cache-path $(BUILD)/modules -target $*-apple-macos14.0 -O Sources/*.swift -o $@

universal: $(BUILD)/A5OSK-arm64 $(BUILD)/A5OSK-x86_64 $(BUILD)/A5OSK.icns Info.plist LICENSE
	mkdir -p "$(UNIVERSAL)/Contents/MacOS" "$(UNIVERSAL)/Contents/Resources"
	cp Info.plist "$(UNIVERSAL)/Contents/"
	cp $(BUILD)/A5OSK.icns LICENSE "$(UNIVERSAL)/Contents/Resources/"
	xcrun lipo -create $(BUILD)/A5OSK-arm64 $(BUILD)/A5OSK-x86_64 -output "$(UNIVERSAL)/Contents/MacOS/A5 OSK"
	codesign --force --sign - --timestamp=none "$(UNIVERSAL)"
	codesign --verify --strict --all-architectures "$(UNIVERSAL)"

release-app: universal
	/bin/bash Tools/signing.sh --release sign "$(UNIVERSAL)"

dmg: release-app
	/bin/bash Tools/dmg.sh

setup-signing:
	/bin/bash Tools/signing.sh setup

test-signing: all
	/bin/bash Tests/SigningTests.sh "$(APP)"

$(BUILD):
	mkdir -p $@

$(BUILD)/A5OSK.icns: Tools/Icon.swift | $(BUILD)
	mkdir -p $(BUILD)/A5OSK.iconset
	$(SWIFTC) $< -o $(BUILD)/icon
	$(BUILD)/icon
	iconutil -c icns $(BUILD)/A5OSK.iconset -o $@

$(BUILD)/A5OSK: $(CORE) Sources/main.swift | $(BUILD)
	$(SWIFTC) -O Sources/*.swift -o $@

test: | $(BUILD)
	$(SWIFTC) Sources/Placement.swift Tests/PlacementTests.swift -o $(BUILD)/placement-test
	$(BUILD)/placement-test
	$(SWIFTC) $(CORE) Tests/DoubaoVoiceTests.swift -o $(BUILD)/voice-test
	$(BUILD)/voice-test
	$(SWIFTC) Sources/StatusMenu.swift Tests/StatusMenuTests.swift -o $(BUILD)/menu-test
	$(BUILD)/menu-test
	$(SWIFTC) Sources/LockKeyboard.swift Tests/LockKeyboardTests.swift -o $(BUILD)/lock-keyboard-test
	$(BUILD)/lock-keyboard-test
	$(SWIFTC) Sources/PopupPolicy.swift Tests/AutoShowTests.swift -o $(BUILD)/policy-test
	$(BUILD)/policy-test
	$(SWIFTC) Sources/KeyLayout.swift Tests/LayoutTests.swift -o $(BUILD)/layout-test
	$(BUILD)/layout-test
	$(SWIFTC) $(CORE) Tests/ShortcutOrderTests.swift Tests/KeyboardTests.swift -o $(BUILD)/test
	$(BUILD)/test
	$(SWIFTC) Sources/EditableTarget.swift Tests/TargetTests.swift -o $(BUILD)/target-test
	$(BUILD)/target-test
