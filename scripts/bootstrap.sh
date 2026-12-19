#!/usr/bin/env bash
# Creates the Flutter platform files (android/) around our sources and adds
# the packages. Safe to run again: `flutter create` never overwrites files
# that already exist (lib/main.dart, pubspec.yaml, analysis_options.yaml).
#
# Usage (from the repository root):  ./scripts/bootstrap.sh
set -euo pipefail

cd "$(dirname "$0")/.."

command -v flutter >/dev/null || { echo "flutter not found in PATH"; exit 1; }

echo "==> Generating Android platform files"
flutter create . \
  --platforms=android \
  --org com.peacebreak42 \
  --project-name peace_break \
  --empty

# The template sometimes adds a counter-app test that does not compile
# against our main.dart.
rm -f test/widget_test.dart

echo "==> Adding packages (latest compatible versions)"
flutter pub add material_ui flame flutter_riverpod go_router supabase_flutter uuid
flutter pub add dev:flutter_lints

if [ ! -f env.json ]; then
  cp env.example.json env.json
  echo "==> env.json created from the template: fill FAKE_PASSWORD (and Supabase keys later)"
fi

echo "==> Checks"
flutter analyze
flutter test

echo
echo "Done. Run on the phone:  flutter run --dart-define-from-file=env.json"
