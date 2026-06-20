PROJECT_NAME = PokeTrainerLab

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

.PHONY: format
format:
	swiftformat App DesignSystem Domain Data Features Tests \
		PokeTrainerLabDomain/Sources PokeTrainerLabDomain/Tests \
		PokeTrainerLabData/Sources PokeTrainerLabData/Tests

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
