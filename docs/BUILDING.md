# Сборка AVET из исходников

## Требования

- **Flutter / Dart SDK:** Dart `^3.10.4` (см. `app/pubspec.yaml`).
- **Java:** JDK 17.
- **Android SDK & NDK:** `minSdk 24` (Android 7.0+), NDK 28+ (или установленный NDK в `$ANDROID_HOME/ndk/`).
- **Go:** `1.25.5+` (для сборки `avcore.aar`).
- **gomobile (форк SagerNet):** `github.com/sagernet/gomobile@v0.1.12`.
- **Python 3:** для применения патчей в `core/patch-singbox.sh`.

## 1. Сборка Go-ядра (`avcore.aar`)

Убедитесь, что заданы переменные `ANDROID_HOME` (или `ANDROID_SDK_ROOT`) и `ANDROID_NDK_HOME`, а `gomobile` доступен в `PATH`:

```bash
go install github.com/sagernet/gomobile/cmd/gomobile@v0.1.12
go install github.com/sagernet/gomobile/cmd/gobind@v0.1.12
gomobile init
```

Соберите `avcore.aar` и скопируйте его в проект Android:

```bash
cd core
bash ./build-android.sh
cp bin/avcore.aar ../app/android/app/libs/avcore.aar
```

> Скрипт `core/patch-singbox.sh` автоматически загрузит `github.com/sagernet/sing-box@v1.14.10` в `GOMODCACHE` (если его ещё нет), создаст `core/patched/sing-box` и применит все патчи.

## 2. Тестирование и сборка APK

```bash
cd app
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64
```

Готовый APK появится по пути:
`app/build/app/outputs/flutter-apk/app-release.apk`

## AVET Mini

```bash
ABI=arm bash core/build-android.sh      # ядро для 32-битных телефонов (по желанию)
cd mini
bash sync.sh                            # берёт общую логику, сервис и ядро из ../app
flutter test
flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64
```

## AVET для Windows

Нужны Visual Studio Build Tools (C++), Go и Inno Setup 6.

```bash
bash tools/build-pc.sh <папка для установщика>
```

Скрипт собирает ядро `avet-core.exe` (`core/build-windows.sh`), программу и установщик. Пути к библиотекам Visual C++ и Inno Setup заданы в начале скрипта под машину автора.

## 3. Подпись release-сборки (опционально)

По умолчанию без файла подписи Gradle подпишет release APK отладочным ключом. Для собственной подписи создайте `app/android/key.properties` (файл уже в `.gitignore`):

```properties
storePassword=...
keyPassword=...
keyAlias=...
storeFile=/absolute/path/to/release.keystore
```

## 4. Проверка контрольной суммы

```bash
sha256sum app/build/app/outputs/flutter-apk/app-release.apk
```
