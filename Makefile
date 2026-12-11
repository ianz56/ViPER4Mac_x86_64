PROJECT    := ViPER4Mac.xcodeproj
CONFIG     := Release
ARCH       := x86_64
BUILD_DIR  := build/$(CONFIG)

APP_NAME    := ViPER4Mac.app
DRIVER_NAME := ViPER4Mac.driver

APP_SRC    := $(BUILD_DIR)/$(APP_NAME)
DRIVER_SRC := $(BUILD_DIR)/$(DRIVER_NAME)

APP_DST    := /Applications/$(APP_NAME)
DRIVER_DST := /Library/Audio/Plug-Ins/HAL/$(DRIVER_NAME)

PKG_DIR    := build/pkg
PKG_ROOT   := $(PKG_DIR)/root
PKG_OUT    := build/ViPER4Mac.pkg
VERSION    := 1.0.0
DRIVER_VERSION := 1.0.0
LIBASPL_A  := Vendor/libASPL/build/Release/install/lib/libASPL.a

.PHONY: all app driver build fix-plist resign install uninstall clean test package release-artifacts

all: build

# ── Swift App ─────────────────────────────────────────────────────
app:
	xcodebuild -project $(PROJECT) -target ViPER4Mac \
		-configuration $(CONFIG) \
		MARKETING_VERSION=$(VERSION) \
		ONLY_ACTIVE_ARCH=NO ARCHS=$(ARCH) \
		BUILD_DIR=$(CURDIR)/build

$(LIBASPL_A):
	$(MAKE) -C Vendor/libASPL release_build CMAKE_ARGS="-Wno-dev -DCMAKE_OSX_ARCHITECTURES=$(ARCH) -DCMAKE_OSX_DEPLOYMENT_TARGET=15.7"
	cmake --install Vendor/libASPL/build/Release --prefix "$(CURDIR)/Vendor/libASPL/build/Release/install"

# ── Driver (Xcode builds the bundle) ──────────────────────────────
driver: $(LIBASPL_A)
	xcodebuild -project $(PROJECT) -target ViPERDSP \
		-configuration $(CONFIG) \
		MARKETING_VERSION=$(DRIVER_VERSION) \
		ONLY_ACTIVE_ARCH=NO ARCHS=$(ARCH) \
		BUILD_DIR=$(CURDIR)/build
	xcodebuild -project $(PROJECT) -target ViPERDriver \
		-configuration $(CONFIG) \
		MARKETING_VERSION=$(DRIVER_VERSION) \
		ONLY_ACTIVE_ARCH=NO ARCHS=$(ARCH) \
		BUILD_DIR=$(CURDIR)/build

# ── Patch Info.plist after Xcode overwrites it ────────────────────
fix-plist:
	@echo "Patching driver Info.plist..."
	@python3 -c "import plistlib; path='build/Release/ViPER4Mac.driver/Contents/Info.plist'; f=open(path,'rb'); pl=plistlib.load(f); f.close(); pl.pop('AudioServerPlugIn_XPCServiceName',None); pl['CFPlugInFactories']={'A2E1C4F1-9B23-4A84-9D5D-7E1A4F6B8C9D':'ViPER4Mac_Create'}; pl['CFPlugInTypes']={'443ABAB8-E7B3-491A-B985-BEB9187030DB':['A2E1C4F1-9B23-4A84-9D5D-7E1A4F6B8C9D']}; f=open(path,'wb'); plistlib.dump(pl,f); f.close(); print('Plist patched with correct UUIDs')"

# ── Re-sign after plist patch ─────────────────────────────────────
resign:
	@echo "Re-signing driver..."
	codesign -f -s - "build/Release/ViPER4Mac.driver"
	@echo "Re-signed"

# ── Full build ────────────────────────────────────────────────────
build: app driver fix-plist resign
	@echo ""
	@echo "Full build complete. Bundle structure:"
	@find build/Release/ViPER4Mac.driver -type f | sort
	@echo ""
	@echo "Architecture check:"
	@file build/Release/ViPER4Mac.driver/Contents/MacOS/ViPER4Mac
	@echo ""
	@echo "Plist check:"
	@grep -A1 "XPCService\|PlugInFact\|PlugInType" \
		build/Release/ViPER4Mac.driver/Contents/Info.plist || \
		echo "No XPC key - good!"

# ── Install ───────────────────────────────────────────────────────
install: build
	@echo "Installing ViPER4Mac..."
	-osascript -e 'tell application "ViPER4Mac" to quit' 2>/dev/null
	sudo rm -rf $(DRIVER_DST) $(APP_DST)
	sudo cp -R $(DRIVER_SRC) $(DRIVER_DST)
	sudo cp -R $(APP_SRC)    $(APP_DST)
	sudo chown -R root:wheel $(DRIVER_DST)
	sudo chmod -R 755        $(DRIVER_DST)
	sudo xattr -cr           $(DRIVER_DST)
	sudo codesign -f -s -    $(DRIVER_DST)
	@echo "Restarting coreaudiod..."
	sudo killall coreaudiod 2>/dev/null || true
	sleep 5
	@echo "Checking..."
	system_profiler SPAudioDataType | grep -q "ViPER4Mac" \
		&& echo "Driver loaded!" \
		|| echo "Driver not found"
	open $(APP_DST)

# ── Uninstall ─────────────────────────────────────────────────────
uninstall:
	-osascript -e 'tell application "ViPER4Mac" to quit' 2>/dev/null
	sleep 1
	-sudo rm -rf $(APP_DST) $(DRIVER_DST)
	sudo killall coreaudiod 2>/dev/null || true
	@echo "Done."

# ── Clean ─────────────────────────────────────────────────────────
clean:
	rm -rf build

# Portable audio-format and shared-ring regression tests.
test:
	mkdir -p build/tests
	$(CXX) -std=c++17 -Wall -Wextra -Werror -I . \
		-fsyntax-only tests/shared_ring_header_test.cpp
	$(CC) -std=c11 -Wall -Wextra -Werror \
		-I ViPERDriver/Connection \
		tests/audio_primitives_test.c \
		ViPERDriver/Connection/ViPERSharedRingAtomics.c \
		ViPERDriver/Connection/ViPERAudioMath.c \
		-lm -o build/tests/audio-primitives-test
	build/tests/audio-primitives-test
	$(CXX) -std=c++17 -Wall -Wextra -Wno-unused-parameter \
		-I ViPERDSP -I ViPERDSP/include \
		tests/dynamic_system_pumping_test.cpp \
		ViPERDSP/viper/effects/DynamicSystem.cpp \
		ViPERDSP/viper/effects/SoftwareLimiter.cpp \
		ViPERDSP/viper/utils/DynamicBass.cpp \
		ViPERDSP/viper/utils/PolesFilter.cpp \
		ViPERDSP/viper/utils/Biquad.cpp \
		-lm -o build/tests/dynamic-system-pumping-test
	build/tests/dynamic-system-pumping-test

# ── Package ───────────────────────────────────────────────────────
package: build
	@echo "Building installer package..."
	rm -rf $(PKG_DIR)
	mkdir -p $(PKG_ROOT)/Applications
	mkdir -p "$(PKG_ROOT)/Library/Audio/Plug-Ins/HAL"
	mkdir -p $(PKG_DIR)/scripts
	cp -R $(APP_SRC) $(PKG_ROOT)/Applications/
	cp -R $(DRIVER_SRC) "$(PKG_ROOT)/Library/Audio/Plug-Ins/HAL/"
	cp installer/preinstall  $(PKG_DIR)/scripts/preinstall
	cp installer/postinstall $(PKG_DIR)/scripts/postinstall
	chmod +x $(PKG_DIR)/scripts/preinstall \
	         $(PKG_DIR)/scripts/postinstall
	pkgbuild \
		--root $(PKG_ROOT) \
		--scripts $(PKG_DIR)/scripts \
		--identifier com.viper4mac.pkg \
		--version $(VERSION) \
		--ownership recommended \
		--install-location / \
		$(PKG_DIR)/ViPER4Mac-component.pkg
	sed 's/version="1.0.0"/version="$(VERSION)"/g' \
		installer/Distribution.xml > $(PKG_DIR)/Distribution.xml
	productbuild \
		--distribution $(PKG_DIR)/Distribution.xml \
		--package-path $(PKG_DIR) \
		--resources installer \
		$(PKG_OUT)
	@echo "Package: $(PKG_OUT)"

# Generate a distributable package and its SHA-256 checksum.
release-artifacts: test package
	shasum -a 256 "$(PKG_OUT)" > "$(PKG_OUT).sha256"
	@echo "Checksum: $(PKG_OUT).sha256"
