#!/bin/zsh
# Signs a built app with a Developer ID and has Apple notarize it, through the account signed in to Xcode (Settings > Accounts).
# usage: scripts/notarize.sh TEAMID [folder with the app, ./build by default]     makes <folder>/Maquette-<version>.zip
set -euo pipefail
cd "${0:a:h}/.."
TEAM="${1:?usage: scripts/notarize.sh TEAMID [folder]}"; OUT="${2:-build}"; OUT="${OUT:A}"; WAIT_MIN="${NOTARY_WAIT_MIN:-60}"
NAME="$(sed -n 's/.*static let name = "\(.*\)".*/\1/p' Sources/ModelCore/AppInfo.swift)"; APP="$OUT/$NAME.app"; [[ -d "$APP" ]] || { echo "build it first: scripts/make-app.sh $OUT"; exit 1; }
get() { plutil -extract "$1" raw "$APP/Contents/Info.plist"; }
VERSION="$(get CFBundleShortVersionString)"; W="$OUT/notarize"; A="$W/$NAME.xcarchive"
rm -rf "$W"; mkdir -p "$A/Products/Applications"; ditto "$APP" "$A/Products/Applications/$NAME.app"
cat > "$A/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>ArchiveVersion</key><integer>2</integer><key>Name</key><string>$NAME</string><key>SchemeName</key><string>$NAME</string><key>CreationDate</key><date>$(date -u +%Y-%m-%dT%H:%M:%SZ)</date>
<key>ApplicationProperties</key><dict><key>ApplicationPath</key><string>Applications/$NAME.app</string><key>CFBundleIdentifier</key><string>$(get CFBundleIdentifier)</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string><key>CFBundleVersion</key><string>$(get CFBundleVersion)</string><key>SigningIdentity</key><string></string><key>Team</key><string>$TEAM</string>
<key>Architectures</key><array><string>arm64</string></array></dict></dict></plist>
P
cat > "$W/options.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>method</key><string>developer-id</string><key>signingStyle</key><string>automatic</string><key>teamID</key><string>$TEAM</string><key>destination</key><string>upload</string></dict></plist>
P
xcodebuild -exportArchive -archivePath "$A" -exportPath "$W/upload" -exportOptionsPlist "$W/options.plist" -allowProvisioningUpdates > "$W/upload.log" 2>&1 || { grep -E 'error|Error' "$W/upload.log" | sort -u | head; exit 1; }
echo "sent to Apple, waiting up to $WAIT_MIN min"
for i in {1..$((WAIT_MIN * 2))}; do
  rm -rf "$W/done"; if xcodebuild -exportNotarizedApp -archivePath "$A" -exportPath "$W/done" > "$W/wait.log" 2>&1; then break; fi
  grep -q 'is processing' "$W/wait.log" || { cat "$W/wait.log"; exit 1; }
  (( i < WAIT_MIN * 2 )) || { echo "Apple is still working on it"; exit 1; }; sleep 30
done
xcrun stapler validate "$W/done/$NAME.app"; codesign --verify --strict --deep "$W/done/$NAME.app"; spctl -a -vv -t exec "$W/done/$NAME.app"
ditto -c -k --norsrc --keepParent "$W/done/$NAME.app" "$OUT/$NAME-$VERSION.zip"; echo "$OUT/$NAME-$VERSION.zip"
