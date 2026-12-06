#!/usr/bin/env bash
# Erzeugt die Plattform-Ordner (android, web) und passt Name und Berechtigungen an.
set -euo pipefail
cd "$(dirname "$0")/.."

flutter create --platforms=android,web --org ch.lennieammann --project-name myfinance . >/dev/null
rm -rf test   # Beispiel-Test von flutter create passt nicht zur App

# Android: App-Name und Internet-Berechtigung
MANIFEST=android/app/src/main/AndroidManifest.xml
sed -i 's/android:label="myfinance"/android:label="myFinance"/' "$MANIFEST"
grep -q 'android.permission.INTERNET' "$MANIFEST" || \
  sed -i 's#<application#<uses-permission android:name="android.permission.INTERNET"/>\n    <application#' "$MANIFEST"

# Web: Titel und PWA-Name
sed -i 's#<title>myfinance</title>#<title>myFinance</title>#' web/index.html
sed -i 's/"name": "myfinance"/"name": "myFinance"/; s/"short_name": "myfinance"/"short_name": "myFinance"/' web/manifest.json
sed -i 's/"theme_color": "[^"]*"/"theme_color": "#1B6B5A"/; s/"background_color": "[^"]*"/"background_color": "#1B6B5A"/' web/manifest.json

# Gleicher Signaturschlüssel bei jedem Build, damit Updates ohne Neuinstallation gehen
mkdir -p "$HOME/.android"
cp ci/debug.keystore "$HOME/.android/debug.keystore"

# Lint-Prüfung beim Release-Build abschalten (bekannter Absturz in Plugin-Analysen)
for f in android/app/build.gradle.kts android/app/build.gradle; do
  if [ -f "$f" ] && ! grep -q checkReleaseBuilds "$f"; then
    if [[ "$f" == *.kts ]]; then
      sed -i '0,/^android {/s//android {\n    lint { checkReleaseBuilds = false }/' "$f"
    else
      sed -i '0,/^android {/s//android {\n    lintOptions { checkReleaseBuilds false }/' "$f"
    fi
  fi
done

# Eigenes App-Symbol
for d in mdpi hdpi xhdpi xxhdpi xxxhdpi; do
  cp "ci/icons/ic_launcher_mipmap-$d.png" "android/app/src/main/res/mipmap-$d/ic_launcher.png"
done
cp ci/icons/Icon-192.png ci/icons/Icon-512.png ci/icons/Icon-maskable-192.png ci/icons/Icon-maskable-512.png web/icons/
cp ci/icons/favicon.png web/favicon.png
