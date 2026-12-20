#!/usr/bin/env bash
# Packages build/Peony.app into dist/ as a .dmg for people, a .zip for updaters, and SHA256SUMS,
# then writes dist/peony.rb, the cask the release publishes for pungrumpy/homebrew-tap. Run scripts/build-app.sh first.
# Set NOTARY_APPLE_ID, NOTARY_TEAM_ID and NOTARY_PASSWORD (an app-specific password) to notarize a Developer ID build.
set -euo pipefail
cd "$(dirname "$0")/.."

APP=build/Peony.app
OUT=dist
VERSION="$(sed -n 's/^  "version": "\(.*\)",$/\1/p' package.json)"
NAME="Peony-$VERSION"
[[ -d "$APP" ]] || { echo "No $APP. Run scripts/build-app.sh first." >&2; exit 1; }

rm -rf "$OUT" && mkdir -p "$OUT"
# With an Apple ID that can notarize, staple the ticket to the app before packing it, so it opens offline.
if [[ -n "${NOTARY_APPLE_ID:-}" ]]; then
  ditto -c -k --keepParent "$APP" "$OUT/notarize.zip"
  result="$(xcrun notarytool submit "$OUT/notarize.zip" --wait --output-format json \
    --apple-id "$NOTARY_APPLE_ID" --team-id "$NOTARY_TEAM_ID" --password "$NOTARY_PASSWORD" || true)"
  rm "$OUT/notarize.zip"
  if [[ "$(jq -r .status <<<"$result" 2>/dev/null)" != Accepted ]]; then
    xcrun notarytool log "$(jq -r .id <<<"$result" 2>/dev/null)" \
      --apple-id "$NOTARY_APPLE_ID" --team-id "$NOTARY_TEAM_ID" --password "$NOTARY_PASSWORD" >&2 || true
    echo "Apple didn't notarize $APP: $result" >&2
    exit 1
  fi
  xcrun stapler staple "$APP"
fi
ditto -c -k --keepParent "$APP" "$OUT/$NAME.zip"
# The Applications link lets people drag the app across in the mounted window.
staging="$(mktemp -d)"
ditto "$APP" "$staging/Peony.app"
ln -s /Applications "$staging/Applications"
# hdiutil sometimes fails with "Resource busy" right after a build, so retry a few times.
for attempt in 1 2 3 4 5; do
  hdiutil create -quiet -ov -volname Peony -srcfolder "$staging" -format UDZO "$OUT/$NAME.dmg" && break
  [[ "$attempt" -lt 5 ]] || { echo "hdiutil could not create $OUT/$NAME.dmg." >&2; exit 1; }
  sleep "$attempt"
done
rm -rf "$staging"
(cd "$OUT" && shasum -a 256 "$NAME.dmg" "$NAME.zip" > SHA256SUMS)

SHA="$(shasum -a 256 "$OUT/$NAME.dmg" | cut -d' ' -f1)"
sed -e "s/@VERSION@/$VERSION/" -e "s/@SHA256@/$SHA/" Casks/peony.rb.in > "$OUT/peony.rb"
echo "Packaged $OUT/$NAME.dmg and $OUT/$NAME.zip; cask in $OUT/peony.rb"
