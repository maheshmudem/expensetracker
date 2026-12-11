#!/bin/sh
# Fails if the release APK requests a permission that is not on the allow
# list. The app is offline by design, so INTERNET in particular must never
# appear (a plugin could add it through manifest merging without anyone
# noticing).
#
#   sh tool/check_apk_permissions.sh [path/to/app-release.apk]
#
# Needs `aapt2` or `aapt` from the Android SDK build-tools on PATH, or
# ANDROID_HOME / ANDROID_SDK_ROOT set.

apk=${1:-build/app/outputs/flutter-apk/app-release.apk}
# Notification permissions: local reminders only (docs/security/security.md).
allowed='android.permission.USE_BIOMETRIC android.permission.USE_FINGERPRINT android.permission.POST_NOTIFICATIONS android.permission.RECEIVE_BOOT_COMPLETED android.permission.VIBRATE'

if [ ! -f "$apk" ]; then
  echo "APK not found: $apk"
  exit 2
fi

aapt=$(command -v aapt2 || command -v aapt)
if [ -z "$aapt" ]; then
  sdk=${ANDROID_HOME:-$ANDROID_SDK_ROOT}
  aapt=$(ls "$sdk"/build-tools/*/aapt2 "$sdk"/build-tools/*/aapt2.exe 2>/dev/null | sort | tail -n 1)
fi
if [ -z "$aapt" ]; then
  echo "aapt2 not found; cannot inspect the APK"
  exit 2
fi

permissions=$("$aapt" dump permissions "$apk" | grep -oE "name='[^']+'" | sed "s/name='//; s/'$//" | sort -u)

status=0
for permission in $permissions; do
  case "$permission" in
    *.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION) continue ;; # added by AndroidX, app-private
  esac
  case " $allowed " in
    *" $permission "*) ;;
    *)
      echo "NOT ALLOWED: $permission"
      status=1
      ;;
  esac
done

if [ "$status" -eq 0 ]; then
  echo "APK permissions OK: $(echo $permissions | tr '\n' ' ')"
else
  echo "Add the permission to the allow list in tool/check_apk_permissions.sh"
  echo "only after documenting why in docs/security/security.md."
fi
exit $status
