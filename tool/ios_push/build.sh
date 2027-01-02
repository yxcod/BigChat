#!/bin/bash
# Run from an isolated checkout with a push-capable Apple team selected.
set -euo pipefail
cd "$(dirname "$0")/../.."
case "${1:-}" in
  development|production) env_name="$1" ;;
  *) echo 'usage: QX_JPUSH_APP_KEY=<public AppKey> bash tool/ios_push/build.sh development|production' >&2; exit 2 ;;
esac
[[ "${QX_JPUSH_APP_KEY:-}" =~ ^[A-Za-z0-9]{24}$ ]] || { echo 'Missing or invalid public JPush AppKey' >&2; exit 2; }
config=ios/Flutter/Push.local.xcconfig
( set -C; printf 'CODE_SIGN_ENTITLEMENTS = Runner/Push.entitlements\nQX_APS_ENVIRONMENT = %s\n' "$env_name" > "$config" )
trap 'unlink "$config"' EXIT
args=(--release "--dart-define=QX_JPUSH_APP_KEY=$QX_JPUSH_APP_KEY" "--dart-define=QX_APS_ENVIRONMENT=$env_name")
if [[ "$env_name" = development ]]; then
  flutter build ios "${args[@]}"
  app=build/ios/iphoneos/Runner.app
else
  flutter build ipa "${args[@]}"
  tmp=$(mktemp -d)
  trap 'unlink "$config"; python3 -c "import shutil,sys; shutil.rmtree(sys.argv[1])" "$tmp"' EXIT
  ipa=(build/ios/ipa/*.ipa)
  [[ ${#ipa[@]} = 1 ]] || exit 1
  unzip -q "${ipa[0]}" 'Payload/*' -d "$tmp"
  app="$tmp/Payload/Runner.app"
fi
actual=$(codesign -d --entitlements - "$app" 2>/dev/null | plutil -extract aps-environment raw -)
[[ "$actual" = "$env_name" ]] || { echo 'APNs signing mismatch' >&2; exit 1; }
echo "Verified aps-environment=$actual"
