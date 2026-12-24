#!/bin/bash
# Optional original marketplace brand resources, personal builds only.
# Download explicitly, never at build time or during scrolling.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
stage="$root/build/MarketplaceLogos"
assets="$root/Resources/Assets.xcassets"
mkdir -p "$stage"

fetch() {
  local url="$1" destination="$2" expected="$3"
  curl --fail --location --silent --show-error --max-time 30 "$url" -o "$destination.download"
  local actual
  actual="$(shasum -a 256 "$destination.download" | awk '{print $1}')"
  if [[ "$actual" != "$expected" ]]; then
    printf 'Original logo checksum changed: %s\n' "$url" >&2
    return 1
  fi
  mv "$destination.download" "$destination"
}

# Cardmarket official Downloads page: horizontal mark, black/white.
fetch 'https://images.ctfassets.net/pjhgqryi6myh/20nJa9eqQYU1ZIBsyiYaM2/90e764762c1b84e2e05cab2e51c44d91/CMLogoBlack1_-_Horizontal.png' "$stage/cardmarket-black.png" 7c03ab14ac9a5c1c810a91fceea75b95cd9de961592aab4736797da18d4bdcec
fetch 'https://images.ctfassets.net/pjhgqryi6myh/52vOdOMICP0C3ujJUoCTW3/0e5fd18170f7b75fa8ba281ccfe7f416/CMLogoWhite1_-_Horizontal.png' "$stage/cardmarket-white.png" cbeb0224d82a6e712c9ec6a72f02ee10e3442cbe3e1aab2440785276791a5897
# CardTrader's own website, dark-background mark. No lookalike or rebuild.
fetch 'https://www.cardtrader.com/assets/logo/logo_dark-e62b8636f439108b19a69e4307cb7210c9a4ab33c6f1328c4a1990fe7fc9b4e8.svg' "$stage/cardtrader-dark.svg" e62b8636f439108b19a69e4307cb7210c9a4ab33c6f1328c4a1990fe7fc9b4e8

render() {
  local filename="$1" name="$2"
  local output="$stage/$name.imageset"
  mkdir -p "$output"
  xcrun swift "$root/scripts/render-marketplace-logo.swift" "$stage/$filename" "$output/Logo.png"
  printf '%s\n' '{"images":[{"filename":"Logo.png","idiom":"universal"}],"info":{"author":"xcode","version":1}}' > "$output/Contents.json"
}

render cardmarket-black.png MarketplaceCardmarketBlack
render cardmarket-white.png MarketplaceCardmarketWhite
render cardtrader-dark.svg MarketplaceCardTraderDark

# Copy only verified, rendered asset sets. They are intentionally ignored
# by git; a fresh checkout can build with accessible textual fallbacks.
for name in MarketplaceCardmarketBlack MarketplaceCardmarketWhite MarketplaceCardTraderDark; do
  mkdir -p "$assets/$name.imageset"
  cp "$stage/$name.imageset/Logo.png" "$stage/$name.imageset/Contents.json" "$assets/$name.imageset/"
done
printf 'Original marketplace logos prepared in %s\n' "$assets"
