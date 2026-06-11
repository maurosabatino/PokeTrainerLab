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
	swiftformat App DesignSystem Domain Data Features Tests

.PHONY: clean
clean:
	rm -rf $(PROJECT_NAME).xcodeproj
	rm -rf ~/Library/Developer/Xcode/DerivedData/$(PROJECT_NAME)-*
