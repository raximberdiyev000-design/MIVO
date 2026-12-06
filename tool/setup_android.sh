#!/usr/bin/env bash
# MIVO uchun Android papkasini yaratadi va sozlaydi.
# Ishga tushirish (loyiha ildizidan):  bash tool/setup_android.sh
set -euo pipefail
cd "$(dirname "$0")/.."

command -v flutter >/dev/null || { echo "Flutter SDK topilmadi (https://docs.flutter.dev/get-started/install)"; exit 1; }

if [ ! -d android ]; then
  # `flutter create` mavjud fayllarga tegishi mumkin: zaxira nusxa olamiz.
  backup="$(mktemp -d)"
  cp -a lib pubspec.yaml analysis_options.yaml "$backup"/
  [ -d test ] && cp -a test "$backup"/test || true

  flutter create --org com.mivo --project-name mivo_messenger --platforms android .

  cp -a "$backup"/lib/. lib/
  cp -a "$backup"/pubspec.yaml pubspec.yaml
  cp -a "$backup"/analysis_options.yaml analysis_options.yaml
  [ -d "$backup/test" ] && cp -a "$backup"/test/. test/ || true
  # `flutter create` MyApp'ga bog'langan demo testni qo'shadi; u bizning ilovada ishlamaydi.
  if [ -f test/widget_test.dart ] && grep -q "MyApp" test/widget_test.dart; then rm test/widget_test.dart; fi
  rm -rf "$backup"
fi

python3 tool/patch_android.py
flutter pub get
echo
echo "Tayyor. Keyingi qadam: .env faylini to'ldiring va  flutter run --dart-define-from-file=.env"
