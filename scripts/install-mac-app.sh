#!/bin/bash
# Install the signed native app, without touching its Application Support data.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
source_app="${1:?Usage: install-mac-app.sh path/to/PokeTrainerLabMac.app}"
destination="$HOME/Applications/Poké TrainerLab.app"
bundle_id="com.maurosabatino.poketrainerlab.mac"
registrar="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
plist_value() {
    /usr/libexec/PlistBuddy -c "Print $2" "$1/Contents/Info.plist" 2>/dev/null
}

[[ "$(plist_value "$source_app" CFBundleIdentifier)" == "$bundle_id" ]]
icon="$(plist_value "$source_app" CFBundleIconFile)"
[[ -n "$icon" && -f "$source_app/Contents/Resources/${icon%.icns}.icns" ]]
codesign --verify --deep --strict "$source_app"

# Older generated backup bundles shared the app ID but had no icon.
# Unregister and retain them without the .app extension; never delete them.
for backup in "$root"/build/MacNative/PreviousInstalled-*.app; do
    [[ -d "$backup" ]] || continue
    [[ "$(plist_value "$backup" CFBundleIdentifier || true)" == "$bundle_id" ]] || continue
    backup_icon="$(plist_value "$backup" CFBundleIconFile || true)"
    [[ -z "$backup_icon" || ! -f "$backup/Contents/Resources/${backup_icon%.icns}.icns" ]] || continue
    "$registrar" -u "$backup" || true
    if [[ ! -e "${backup%.app}.bundle" ]]; then mv "$backup" "${backup%.app}.bundle"; fi
done

# A repeat install of the same signed bundle only refreshes registration.
if [[ -d "$destination" ]] &&
   cmp -s "$source_app/Contents/Info.plist" "$destination/Contents/Info.plist" &&
   cmp -s "$source_app/Contents/MacOS/PokeTrainerLabMac" "$destination/Contents/MacOS/PokeTrainerLabMac" &&
   cmp -s "$source_app/Contents/_CodeSignature/CodeResources" "$destination/Contents/_CodeSignature/CodeResources" &&
   codesign --verify --deep --strict "$destination"; then
    echo "La build è già installata: aggiorno solo la registrazione."
else
    # Never replace a live executable (or interrupt an unsaved deck editor).
    if ! swift -e 'import AppKit; import Darwin; exit(NSRunningApplication.runningApplications(withBundleIdentifier: "com.maurosabatino.poketrainerlab.mac").isEmpty ? 0 : 1)'; then
        echo "Chiudi Poké TrainerLab prima di aggiornare l'app Mac." >&2
        exit 1
    fi
    mkdir -p "$(dirname "$destination")" "$root/build/MacInstallArchive"
    archive="$(mktemp -d "$root/build/MacInstallArchive/install.XXXXXXXX")"
    staged="$archive/new.bundle"
    previous="$archive/previous.bundle"
    ditto "$source_app" "$staged"
    codesign --verify --deep --strict "$staged"
    if [[ -e "$destination" ]]; then
        [[ "$(plist_value "$destination" CFBundleIdentifier)" == "$bundle_id" ]]
        "$registrar" -u "$destination" || true
        mv "$destination" "$previous"
    fi
    if ! mv "$staged" "$destination"; then
        if [[ -d "$previous" ]]; then mv "$previous" "$destination"; "$registrar" -f "$destination"; fi
        exit 1
    fi
fi

# Xcode products are runnable but must not take precedence over the installed
# application when Finder, Spotlight or the Dock resolve the bundle ID.
source_seen=false
for product in "$root"/build/MacNative/Build/Products/*/PokeTrainerLabMac.app "$source_app"; do
    [[ -d "$product" && ! "$product" -ef "$destination" ]] || continue
    [[ "$(plist_value "$product" CFBundleIdentifier || true)" == "$bundle_id" ]] || continue
    if [[ "$product" -ef "$source_app" ]]; then
        if "$source_seen"; then continue; fi
        source_seen=true
    fi
    "$registrar" -u "$product" || true
done

# Refresh LaunchServices for this bundle only; do not reset global icon caches.
touch "$destination"
codesign --verify --deep --strict "$destination"
"$registrar" -f "$destination"
swift "$root/scripts/verify-mac-app-icon.swift" "$destination"
echo "Installed $(plist_value "$destination" CFBundleShortVersionString) ($(plist_value "$destination" CFBundleVersion)): $destination"
