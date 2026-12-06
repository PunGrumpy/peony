#!/bin/bash
# Prints the newest macOS SDK whose SwiftUI works without Xcode's macro plugins.
# Command Line Tools can ship an SDK where @State is a macro only Xcode can expand.
# The answer is kept in .build/sdk-path until an SDK entry or the compiler changes.
set -euo pipefail
sdks="$(dirname "$(xcrun --show-sdk-path)")"
swiftc="$(xcrun --find swiftc)"
# swiftc is a link to swift-frontend, so its target's time is part of the key too.
key="$(stat -f '%N %m' "$sdks"/MacOSX*.sdk "$swiftc"; stat -L -f '%m' "$swiftc")"
cache="$(dirname "$0")/../.build/sdk-path"

if [[ -f "$cache" ]]; then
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
    {
      mkdir -p "$(dirname "$cache")" &&
        tmp="$(mktemp "$cache.XXXXXX")" &&
        printf '%s\n%s\n' "$key" "$sdk" > "$tmp" &&
        mv -f "$tmp" "$cache"
    } 2>/dev/null || rm -f "${tmp:-}" 2>/dev/null || true
    exit 0
  fi
done
xcrun --show-sdk-path
