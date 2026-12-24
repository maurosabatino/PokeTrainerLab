PROJECT_NAME = PokeTrainerLab
DESTINATION = platform=iOS Simulator,name=iPhone 17,OS=26.4.1
LANGUAGE ?= it-IT
FALLBACK_LANGUAGE ?= en-US
BUNDLE_ID = com.maurosabatino.poketrainerlab
DEVICE_ID ?=
RELEASE_DERIVED_DATA = build/ReleaseDevice
RELEASE_APP = $(RELEASE_DERIVED_DATA)/Build/Products/Release-iphoneos/$(PROJECT_NAME).app
MAC_SCHEME = PokeTrainerLabMac
MAC_CONFIGURATION ?= Debug
MAC_DERIVED_DATA ?= build/MacNative
MAC_APP = $(MAC_DERIVED_DATA)/Build/Products/$(MAC_CONFIGURATION)/$(MAC_SCHEME).app

.PHONY: setup
setup:
	brew install xcodegen swiftlint swiftformat
	xcodegen generate
	open $(PROJECT_NAME).xcodeproj

.PHONY: generate
generate:
	xcodegen generate

.PHONY: marketplace-logos
marketplace-logos:
	@scripts/fetch-marketplace-logos.sh

.PHONY: open
open:
	open $(PROJECT_NAME).xcodeproj

.PHONY: lint
lint:
	swiftlint

.PHONY: test
test:
	xcodebuild test -scheme $(PROJECT_NAME) CODE_SIGNING_ALLOWED=NO -destination '$(DESTINATION)'

# Native macOS app: local ad-hoc signing, no iOS installation or CloudKit access.
.PHONY: mac-build mac-run mac-test mac-cloud-build
mac-build: generate
	xcodebuild build -project $(PROJECT_NAME).xcodeproj -scheme $(MAC_SCHEME) \
		-configuration $(MAC_CONFIGURATION) -destination 'platform=macOS' \
		-derivedDataPath $(MAC_DERIVED_DATA) CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= CODE_SIGN_ENTITLEMENTS=

# Real Apple Development signature for opt-in CloudKit preview only.
mac-cloud-build: generate
	xcodebuild build -project $(PROJECT_NAME).xcodeproj -scheme $(MAC_SCHEME) \
		-configuration $(MAC_CONFIGURATION) -destination 'platform=macOS' \
		-derivedDataPath $(MAC_DERIVED_DATA) -allowProvisioningUpdates

# Push-enabled signing requires APNs-capable development profiles.
.PHONY: mac-cloud-push-build release-push
mac-cloud-push-build: generate
	xcodebuild build -project $(PROJECT_NAME).xcodeproj -scheme $(MAC_SCHEME) \
		-configuration $(MAC_CONFIGURATION) -destination 'platform=macOS' \
		-derivedDataPath $(MAC_DERIVED_DATA) -allowProvisioningUpdates \
		PTL_MAC_ENTITLEMENTS=MacApp/PokeTrainerLabMacPush.entitlements

release-push: generate
	xcodebuild build -project $(PROJECT_NAME).xcodeproj -scheme $(PROJECT_NAME) \
		-configuration Release -destination 'generic/platform=iOS' \
		-derivedDataPath $(RELEASE_DERIVED_DATA) -allowProvisioningUpdates \
		PTL_IOS_ENTITLEMENTS=Resources/PokeTrainerLabPush.entitlements

# Signed Release install: validate and register the bundle's own artwork.
.PHONY: mac-cloud-install
mac-cloud-install: MAC_CONFIGURATION = Release
mac-cloud-install: mac-cloud-build
	scripts/install-mac-app.sh "$(MAC_APP)"

mac-run: mac-build
	open $(MAC_APP)

mac-test: generate
	xcodebuild test -project $(PROJECT_NAME).xcodeproj -scheme $(MAC_SCHEME) \
		-configuration $(MAC_CONFIGURATION) -destination 'platform=macOS' \
		-derivedDataPath $(MAC_DERIVED_DATA) -parallel-testing-enabled NO \
		CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= CODE_SIGN_ENTITLEMENTS=

# Release on a physical device (performance checks must run optimized,
# never Debug): `make devices` lists paired devices and their identifiers,
# then `make release-run DEVICE_ID=<identifier>` builds Release, installs
# and launches. `make release` only builds; `make release-install` builds
# and installs without launching.
.PHONY: devices
devices:
	xcrun devicectl list devices

.PHONY: release
release: generate
	xcodebuild build -project $(PROJECT_NAME).xcodeproj -scheme $(PROJECT_NAME) \
		-configuration Release -destination 'generic/platform=iOS' \
		-derivedDataPath $(RELEASE_DERIVED_DATA) -allowProvisioningUpdates

.PHONY: check-device
check-device:
	@if [ -z "$(DEVICE_ID)" ]; then \
		echo "DEVICE_ID mancante: esegui 'make devices' e riprova con DEVICE_ID=<identifier>"; \
		exit 1; \
	fi

.PHONY: release-install
release-install: check-device release
	xcrun devicectl device install app --device $(DEVICE_ID) $(RELEASE_APP)

.PHONY: release-run
release-run: release-install
	xcrun devicectl device process launch --device $(DEVICE_ID) $(BUNDLE_ID)

.PHONY: format
format:
	swiftformat App MacApp PokeTrainerLabDesignSystem Domain Data Features Tests \
		PokeTrainerLabDomain/Sources PokeTrainerLabDomain/Tests \
		PokeTrainerLabData/Sources PokeTrainerLabData/Tests

.PHONY: agent-check
agent-check:
	@scripts/check-agent-readiness.sh

.PHONY: agent-index
agent-index:
	@scripts/codegraph-index.sh

.PHONY: asef-build
asef-build:
	swift build --package-path Tools/ASEF

.PHONY: asef-test
asef-test:
	swift test --package-path Tools/ASEF

.PHONY: asef-analyze
asef-analyze:
	swift run --package-path Tools/ASEF asef analyze --path . --format markdown

.PHONY: check-file-map
check-file-map:
	@tools/check-file-map.sh

.PHONY: check-file-map-strict
check-file-map-strict:
	@tools/check-file-map.sh --strict-only

.PHONY: verify-l10n
verify-l10n:
	@tools/verify-l10n.sh

.PHONY: verify-l10n-strict
verify-l10n-strict:
	@tools/verify-l10n.sh --strict-only

.PHONY: data-reset
data-reset:
	cd PokeTrainerLabData && swift run PokeTrainerDataCLI reset --database ../Data/poketrainerlab.sqlite

.PHONY: data-sync-metadata
data-sync-metadata:
	cd PokeTrainerLabData && swift run PokeTrainerDataCLI sync-metadata --database ../Data/poketrainerlab.sqlite --language $(LANGUAGE)

.PHONY: data-sync-cards
data-sync-cards:
	cd PokeTrainerLabData && swift run PokeTrainerDataCLI sync-cards --database ../Data/poketrainerlab.sqlite --set $(SET) --language $(LANGUAGE)

.PHONY: data-sync-catalog
data-sync-catalog:
	cd PokeTrainerLabData && swift run PokeTrainerDataCLI sync-catalog --database ../Data/poketrainerlab.sqlite --language $(LANGUAGE)

.PHONY: data-compare-language
data-compare-language:
	cd PokeTrainerLabData && swift run PokeTrainerDataCLI compare-language --database ../Data/poketrainerlab.sqlite --set $(SET) --primary $(LANGUAGE) --fallback $(FALLBACK_LANGUAGE)

.PHONY: data-inspect-set
data-inspect-set:
	cd PokeTrainerLabData && swift run PokeTrainerDataCLI inspect-set --database ../Data/poketrainerlab.sqlite --set $(SET) --language it-IT

.PHONY: data-validate
data-validate:
	cd PokeTrainerLabData && swift run PokeTrainerDataCLI validate --database ../Data/poketrainerlab.sqlite

.PHONY: data-validate-set
data-validate-set:
	cd PokeTrainerLabData && swift run PokeTrainerDataCLI validate-set --database ../Data/poketrainerlab.sqlite --set $(SET) --language it-IT

.PHONY: data-report
data-report:
	mkdir -p DataReports
	cd PokeTrainerLabData && swift run PokeTrainerDataCLI report --database ../Data/poketrainerlab.sqlite --output ../DataReports/data-quality.md

.PHONY: data-report-resolved
data-report-resolved:
	cd PokeTrainerLabData && swift run PokeTrainerDataCLI report-resolved --database ../Data/poketrainerlab.sqlite --language $(LANGUAGE) --fallback $(FALLBACK_LANGUAGE) --output ../DataReports/resolved-data-quality.md

.PHONY: data-report-set
data-report-set:
	mkdir -p DataReports
	cd PokeTrainerLabData && swift run PokeTrainerDataCLI report-set --database ../Data/poketrainerlab.sqlite --set $(SET) --language it-IT --output ../DataReports/$(SET).md

.PHONY: data-check
data-check:
	$(MAKE) data-inspect-set SET=$(SET)
	$(MAKE) data-validate-set SET=$(SET)
	$(MAKE) data-report-set SET=$(SET)

.PHONY: data-full-check
data-full-check:
	$(MAKE) data-sync-catalog
	$(MAKE) data-validate
	$(MAKE) data-report

.PHONY: clean
clean:
	rm -rf $(PROJECT_NAME).xcodeproj
	rm -rf ~/Library/Developer/Xcode/DerivedData/$(PROJECT_NAME)-*
