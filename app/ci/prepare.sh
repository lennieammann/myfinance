#!/usr/bin/env bash
# Erzeugt den Web-Ordner und passt Name und App-Symbol an.
set -euo pipefail
cd "$(dirname "$0")/.."

flutter create --platforms=web --org ch.lennieammann --project-name myfinance . >/dev/null
rm -rf test   # Beispiel-Test von flutter create passt nicht zur App

# Web: Titel und PWA-Name
sed -i 's#<title>myfinance</title>#<title>myFinance</title>#' web/index.html
sed -i 's/"name": "myfinance"/"name": "myFinance"/; s/"short_name": "myfinance"/"short_name": "myFinance"/' web/manifest.json
sed -i 's/"theme_color": "[^"]*"/"theme_color": "#1B6B5A"/; s/"background_color": "[^"]*"/"background_color": "#1B6B5A"/' web/manifest.json

# Eigenes App-Symbol
cp ci/icons/Icon-192.png ci/icons/Icon-512.png ci/icons/Icon-maskable-192.png ci/icons/Icon-maskable-512.png web/icons/
cp ci/icons/favicon.png web/favicon.png
