#!/usr/bin/env bash
# Brings what Mini shares with AVET from ../app: the logic, the Android service and the core. Run before a build or the
# tests. The copies are not in git: they are edited in ../app.
set -euo pipefail
cd "$(dirname "$0")"
for d in config core data platform routing state subscription update; do
  rm -rf "lib/$d" && cp -r "../app/lib/$d" "lib/$d"
done
mkdir -p android/app/libs android/app/src/main/kotlin
cp -r ../app/android/gradle ../app/android/gradlew ../app/android/gradlew.bat ../app/android/gradle.properties \
  ../app/android/build.gradle.kts ../app/android/settings.gradle.kts android/
for f in key.properties local.properties; do
  if [[ -f "../app/android/$f" ]]; then cp "../app/android/$f" android/; fi
done
cp ../app/android/app/libs/avcore.aar android/app/libs/
# the core for 32-bit phones beside it (ABI=arm bash ../core/build-android.sh); AVET itself ships arm64 only
rm -rf android/app/src/main/jniLibs
if [[ -f ../core/bin/avcore-arm.aar ]]; then
  mkdir -p android/app/src/main/jniLibs/armeabi-v7a
  unzip -p ../core/bin/avcore-arm.aar jni/armeabi-v7a/libavcore.so > android/app/src/main/jniLibs/armeabi-v7a/libavcore.so
fi
rm -rf android/app/src/main/kotlin/app && cp -r ../app/android/app/src/main/kotlin/app android/app/src/main/kotlin/
rm -rf android/app/src/main/res && cp -r ../app/android/app/src/main/res android/app/src/main/res
# one launcher icon, none of the tinted ones
find android/app/src/main/res -name 'ic_launcher_a[0-9]*' -delete
# Mini's own icon over AVET's
cp -r icon/res/. android/app/src/main/res/
