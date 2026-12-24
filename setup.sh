#!/bin/bash
# Run once: bash setup.sh
set -e
cd "$(dirname "$0")"
command -v flutter >/dev/null || { echo "Flutter is not installed. See README.md, step 1."; exit 1; }
# Adds the android/ folder; files that already exist here are kept.
flutter create --platforms=android --org com.finpilot --project-name finpilot_ai .
# Stop Android from backing up financial data to the cloud.
MANIFEST=android/app/src/main/AndroidManifest.xml
grep -q allowBackup "$MANIFEST" || perl -pi -e 's/<application/<application\n        android:allowBackup="false"/' "$MANIFEST"
flutter pub get
flutter analyze || true
flutter test
