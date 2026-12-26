# Архитектура AVET

AVET состоит из трёх слоёв: **Flutter-приложения** (`app/` и лёгкая редакция `mini/`), **нативного хоста** (`Android Kotlin` и `Windows Win32 C++`) и **пропатченного Go-ядра** (`avcore.aar` / `avet-core.exe`) на базе **`sing-box v1.14.10`**.

```text
┌───────────────────────────────────────────────────────────────────┐
│               Flutter + Riverpod (app/lib · mini/lib)             │
│  5 стилей UI (Sand/Atlas/Studio/Mosaic/Glass) · Подписки · Сайты  │
└───────────────┬───────────────────────────────────┬───────────────┘
                │ MethodChannel                     │ MethodChannel
┌───────────────▼──────────────────┐ ┌──────────────▼───────────────┐
│      Android Native (Kotlin)     │ │    Windows Native (Win32)    │
│  MainActivity · AvetService      │ │  FlutterWindow · Tray        │
│  4 виджета · AvetTile · Rescue   │ │  WindowsHost · WindowsConfig │
└───────────────┬──────────────────┘ └──────────────┬───────────────┘
                │ gomobile bind                     │ subprocess + API
┌───────────────▼───────────────────────────────────▼───────────────┐
│            Go Core: avcore.aar / avet-core.exe (core/)            │
│    sing-box v1.14.10 + патчи (smart · tcpping · xhttp · pin)      │
└───────────────────────────────────────────────────────────────────┘
```

## 1. Flutter-слой (`app/lib/` и `mini/lib/`)

- **`ui/`** — 5 стилей главного экрана (`home_soft.dart` **Sand** по умолчанию, `home_atlas.dart` **Atlas**, `home_studio.dart` **Studio**, `home_mosaic.dart` **Mosaic**, `home_page.dart` **Glass**), а также вкладки статистики (`stats_page.dart`), соединений (`connections_page.dart`), топологии потоков (`topology_page.dart`), treemap-карты трафика (`traffic_page.dart`), серверов (`servers_page.dart`) и настроек (`settings_page.dart` + части подписок, DNS, игр и `.avet`-бэкапа).
- **`state/`** и **`collector.dart`** — движок `Engine` (`engine.dart`), фоновый сборщик статистики `Collector`, быстрый пересчёт деградировавших серверов `SlowAuto` (`slow_auto.dart`), экспорт/импорт резервных копий `.avet` (`engine_backup.dart`).
- **`subscription/`** — парсеры и загрузчики подписок (`fetch.dart`, `clash.dart`, `json_config.dart`, `links.dart`, `tls_extras.dart`, `xhttp.dart`) с детерминированным fallback `x-hwid`.
- **`routing/`** и **`config/`** — раздельная сборка пулов Wi‑Fi / LTE (`config_builder.dart`, `networks.dart`), маршрутизация по группам, приложениям, странам пребывания (`abroad.dart`), играм (`games.dart`), Google FCM push и IP/CIDR (`rules.dart`).
- **`platform/`** — адаптация конфигурации и управление `avet-core.exe` на Windows (`windows_host.dart`, `windows_config.dart`, `window_chrome.dart`).
- **`app/test/`** — 66 тестовых наборов (550+ модульных, виджетных и интеграционных проверок с валидацией конфигов реальным бинарником `sing-box`).

## 2. Нативные слои

### Android (`app/android/app/src/main/kotlin/app/avet/`)
- **`AvetService.kt`** — `VpnService` (`specialUse`), мониторинг сети, фоновая автопауза «Домашний Wi‑Fi», резервный DNS-кэш (`dns_cache.json`), управление фоновым `Collector` и уведомлением со сменой сервера.
- **`AvetWidget.kt` и `AvetWidgetRenderer.kt`** — 4 фиксированных виджета рабочего стола (`1×1`, `2×1`, `4×1`, `4×2`) с поддержкой всех 5 тем и неэкспортированным `AvetWidgetToggleReceiver`.
- **`Rescue.kt` и `Stall.kt`** — детекция «немых» серверов (соединения висят, трафик не течёт) в фоне с проверкой реальной загрузкой 100 КБ.
- **`MainActivity.kt`**, **`AvetTile.kt`**, **`BootReceiver.kt`**, **`Diag.kt`** — системный мост, смена цветных иконок рабочего стола, плитка быстрых настроек и автовозобновление после перезагрузки или обновления APK.

### Windows (`app/windows/runner/`)
- **`main.cpp` и `flutter_window.cpp`** — контроль единственного экземпляра (с поддержкой UIPI), Job Object для гарантированной остановки `avet-core.exe`, адаптивное масштабирование окна под DPI/монитор, DWM-окрашивание заголовка в цвет темы и запуск автообновлений с выходом из Job Object.
- **`tray.cpp`** — системный трей с живым статусом, пингом, переключением «Быстрый сервер» и выбором страны.

## 3. Go-ядро (`core/`)

Скрипты `core/build-android.sh` и `core/build-windows.sh` собирают `avcore.aar` (и `avcore-arm.aar` для 32-битного `AVET Mini`) и `avet-core.exe` на базе **`sing-box v1.14.10`**. Перед компиляцией `core/patch-singbox.sh` применяет патчи:

| Патч | Назначение |
| :--- | :--- |
| Изоляция истории `site-*` / `ai-*` | Отдельный `HistoryStorage` для групп мульти-серверов, чтобы проверки сайтов не перезаписывали задержки основного автовыбора. |
| `core/smart/` | Умный `urltest` (`urltest_smart.go`): учитывает скорость, стабильность, привычки (`habits.json` с автосохранением при закрытии) и защищает от ложных переключений при обрыве базовой сети. |
| `core/tcpping/` | Быстрая TCP-предпроверка портов (привязанная к жизненному циклу активного `OutboundManager`) для мгновенного отсева недоступных серверов. |
| `core/xhttp/` | Поддержка транспорта XHTTP (HTTP/1.1, HTTP/2 и HTTP/3 QUIC с полным освобождением транспортов пула). |
| `core/pin/` | Проверка TLS-сертификатов (`pcs=` / `pinnedPeerCertSha256`) по SHA-256 листового сертификата или криптографически проверенной цепочки CA. |
| `core/timeout/` | Раздельные таймауты проверок и подключений для Wi‑Fi и LTE. |
