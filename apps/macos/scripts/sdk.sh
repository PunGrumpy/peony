#!/bin/bash
# Prints the newest macOS SDK whose SwiftUI works without Xcode's macro plugins.
# Command Line Tools can ship an SDK where @State is a macro only Xcode can expand.
# The answer is kept in .build/sdk-path until an SDK entry or the compiler changes.
# To make it probe again, delete apps/macos/.build/sdk-path.
set -euo pipefail
sdks="$(dirname "$(xcrun --show-sdk-path)")"
# The key is the SDK entries and both compilers: the one xcrun finds and the one on
# PATH that runs the probe, with the files they link to. /usr/bin/stat, because
# GNU stat reads -f differently. If the key can't be built, there is no cache.
key="$({
  xc="$(xcrun --find swiftc)" && sc="$(command -v swiftc)" &&
    /usr/bin/stat -f '%N %m' "$sdks"/MacOSX*.sdk "$xc" "$sc" &&
    /usr/bin/stat -L -f '%m' "$xc" "$sc"
} 2>/dev/null)" || key=""
cache="$(dirname "$0")/../.build/sdk-path"

if [[ -n "$key" && -f "$cache" ]]; then
  stored="$(cat "$cache" 2>/dev/null || true)"
  path="${stored##*$'\n'}"
  if [[ "${stored%$'\n'*}" == "$key" && -d "$path" ]]; then echo "$path"; exit 0; fi
fi

dir="$(mktemp -d)"
trap 'rm -rf "$dir"' EXIT
probe="$dir/probe.swift"
printf '%s\n' 'import SwiftUI' 'struct Probe: View {' '  @State private var on = false' \
  '  var body: some View { Toggle("", isOn: $on) }' '}' > "$probe"
for sdk in $(ls -d "$sdks"/MacOSX[0-9]*.sdk | sort -rV); do
  if swiftc -sdk "$sdk" -typecheck "$probe" 2>/dev/null; then
    echo "$sdk"
    # The cache is only a shortcut: if it can't be written, the next run probes again.
    [[ -n "$key" ]] && {
      mkdir -p "$(dirname "$cache")" &&
        tmp="$(mktemp "$cache.XXXXXX")" &&
        printf '%s\n%s\n' "$key" "$sdk" > "$tmp" &&
        mv -f "$tmp" "$cache"
    } 2>/dev/null || rm -f "${tmp:-}" 2>/dev/null || true
    exit 0
  fi
done
xcrun --show-sdk-path
