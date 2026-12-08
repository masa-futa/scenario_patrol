#!/usr/bin/env bash
# Usage: .github/scripts/pin_patrol.sh <patrol version>
#
# Makes example/ resolve the given patrol version, as an app that depends on
# scenario_patrol would: on its own, outside the pub workspace, so the
# workspace's dev dependencies (test, build_test, patrol_finders) do not
# constrain the versions or the Flutter SDK. The runtime and the generator
# still come from this checkout. Fails when pub resolves another version.
set -euo pipefail

patrol="$1"
cd "$(dirname "$0")/../../example"

# Leave the workspace. -i.bak works with both GNU and BSD sed.
sed -i.bak '/^resolution: workspace$/d' pubspec.yaml
rm pubspec.yaml.bak

cat > pubspec_overrides.yaml <<EOF
dependency_overrides:
  patrol: $patrol
  # scenario_patrol depends on the generator from pub.dev; use this checkout's.
  scenario_patrol_generator:
    path: ../packages/scenario_patrol_generator
EOF

# analysis_options.yaml includes package:lints, which the workspace root
# provided. This also runs pub get.
flutter pub add dev:lints:^6.0.0

resolved=$(grep -A7 '^  patrol:$' pubspec.lock | sed -n 's/^    version: "\(.*\)"$/\1/p')
echo "Resolved patrol $resolved"
if [ "$resolved" != "$patrol" ]; then
  echo "::error::Expected patrol $patrol, but pub resolved ${resolved:-nothing}."
  exit 1
fi
