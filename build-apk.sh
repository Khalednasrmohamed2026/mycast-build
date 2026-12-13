#!/usr/bin/env bash
# Local build of the Android .apk (needs Flutter SDK + Android SDK, internet).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"
[ -d my_cast_mobile ] || flutter create my_cast_mobile --org com.mycast
cp -r overlay/. my_cast_mobile/
rm -rf my_cast_mobile/test
cd my_cast_mobile
for f in android/app/build.gradle.kts android/app/build.gradle; do
  if [ -f "$f" ]; then
    sed -i.bak -E 's/minSdk(Version)?[ =]+flutter\.minSdkVersion/minSdk = 23/' "$f"
    grep -q "minSdk = 23" "$f" || { echo "minSdk patch did not apply in $f - set minSdk = 23 manually"; exit 1; }
  fi
done
flutter pub get
flutter build apk --release
ls -la build/app/outputs/flutter-apk/app-release.apk
