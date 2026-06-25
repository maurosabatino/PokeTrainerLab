PROJECT_NAME = PokeTrainerLab
DESTINATION = platform=iOS Simulator,name=iPhone 17,OS=26.4.1

.PHONY: setup
setup:
	brew install xcodegen swiftlint swiftformat
	xcodegen generate
	open $(PROJECT_NAME).xcodeproj

.PHONY: generate
generate:
	xcodegen generate

.PHONY: open
open:
	open $(PROJECT_NAME).xcodeproj

.PHONY: lint
lint:
	swiftlint

.PHONY: test
test:
	xcodebuild test -scheme $(PROJECT_NAME) CODE_SIGNING_ALLOWED=NO -destination '$(DESTINATION)'

.PHONY: format
format:
	swiftformat App DesignSystem Domain Data Features Tests \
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

.PHONY: clean
clean:
	rm -rf $(PROJECT_NAME).xcodeproj
	rm -rf ~/Library/Developer/Xcode/DerivedData/$(PROJECT_NAME)-*
