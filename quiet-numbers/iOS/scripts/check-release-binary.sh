#!/usr/bin/env bash
# Builds an app in Release for a generic iOS device (no signing) and checks that no debug
# hook made it into the binary (App Review guideline 5.6: nothing that changes behavior
# from launch arguments, environment or test detection). Run it before every archive.
#
#   quiet-numbers/iOS/scripts/check-release-binary.sh <path to the app's iOS folder> [scheme]
#   quiet-numbers/iOS/scripts/check-release-binary.sh quiet-words/iOS
#
# It looks for the family's debug arguments plus every "-flag" string literal found under
# App/ inside #if DEBUG code, and fails on any hit in the Release binary.
set -euo pipefail
DIR="$(cd "${1:?usage: check-release-binary.sh <app iOS folder> [scheme]}" && pwd)"
PROJECT="$(ls -d "$DIR"/*.xcodeproj | head -1)"
SCHEME="${2:-$(basename "$PROJECT" .xcodeproj)}"
DERIVED="${TMPDIR:-/tmp}/release-check-$SCHEME"

xcodebuild build -project "$PROJECT" -scheme "$SCHEME" -configuration Release \
    -destination 'generic/platform=iOS' -derivedDataPath "$DERIVED" \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO -quiet

APP="$(find "$DERIVED/Build/Products/Release-iphoneos" -maxdepth 1 -name '*.app' | head -1)"
BINARY="$APP/$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$APP/Info.plist")"

# The family's hooks, plus any other launch-argument literal the app's code uses.
TOKENS=(-demo -startGame -uiTesting -resetStore -unlockAll -open -date -tutorial -seedKey -level -theme
        -words albumTheme forceLookUp openGuess demoClock completeToday wordLanguageSheet
        -showReminders -refreshFriends -nearlyWon -summaryScene -summaryDay -dailyDay -boardValues
        -slowEffects -storeScene -lostDeal -filled -hint -autoNotes -won -found -marker -lastLevel)
while IFS= read -r token; do TOKENS+=("$token"); done < <(
    grep -rhoE '"-[a-zA-Z][a-zA-Z0-9]+"' "$DIR/App" | tr -d '"' | sort -u)

# The executable plus any embedded framework or dylib.
STRINGS="$( { strings -a "$BINARY"
    if [[ -d "$APP/Frameworks" ]]; then
        find "$APP/Frameworks" \( -name '*.dylib' -o -name '*.framework' \) | while read -r f; do
            [[ -d "$f" ]] && f="$f/$(basename "$f" .framework)"
            [[ -f "$f" ]] && strings -a "$f"
        done
    fi; } || true)"
hits=0
for token in $(printf '%s\n' "${TOKENS[@]}" | sort -u); do
    if grep -qxF -- "$token" <<< "$STRINGS" || grep -qE -- "(^|[^A-Za-z])${token//-/\\-}([^A-Za-z0-9]|$)" <<< "$STRINGS"; then
        echo "FOUND: $token"
        grep -E -- "(^|[^A-Za-z])${token//-/\\-}([^A-Za-z0-9]|$)" <<< "$STRINGS" | head -3 | sed 's/^/    /'
        hits=$((hits + 1))
    fi
done
echo "$(basename "$APP"): ${#TOKENS[@]} tokens checked, $hits found."
[[ $hits -eq 0 ]]
