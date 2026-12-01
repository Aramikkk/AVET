# Архитектура AVET

AVET состоит из трёх слоёв: **Flutter-приложения**, **нативного Android-моста (Kotlin)** и **пропатченного Go-ядра (`avcore.aar`)** на базе `sing-box`.

```text
┌──────────────────────────────────────────────────────────┐
│                 Flutter + Riverpod (app/lib)             │
│  UI (Atlas/Glass/Mosaic/Studio) · Подписки · Маршруты    │
└────────────────────────────┬─────────────────────────────┘
                             │ MethodChannel / EventChannel
┌────────────────────────────▼─────────────────────────────┐
│                Android Native (Kotlin)                   │
│  MainActivity · AvetService (VpnService) · AvetTile      │
└────────────────────────────┬─────────────────────────────┘
                             │ gomobile bind (app.avet)
┌────────────────────────────▼─────────────────────────────┐
│             Go Core: avcore.aar (core/)                  │
│  sing-box v1.14.4 + патчи (smart/tcpping/xhttp/pin/...)  │
└──────────────────────────────────────────────────────────┘
```

## 1. Flutter-слой (`app/lib/`)

- **`ui/`** — экраны и стили (`home_atlas.dart`, `home_page.dart`, `home_mosaic.dart`, `home_studio.dart`, `atlas_map.dart`, `stats_page.dart`, `connections_page.dart`, `servers_page.dart`, `settings_page.dart`).
- **`state/`** — состояние приложения (`engine.dart`, `diag.dart`) на базе `flutter_riverpod`.
- **`subscription/`** — парсеры и загрузчики подписок (`fetch.dart`, `clash.dart`, `json_config.dart`, `links.dart`, `tls_extras.dart`, `xhttp.dart`).
- **`routing/`** — правила маршрутизации и списки доменов/приложений (`routing.dart`, `routing/data/`).
- **`data/`** — модели данных, treemap-расчёт и именование подписок.
- **`app/test/`** — модульные и виджет-тесты (более 30 наборов: маршрутизация, парсеры, белые списки, XHTTP, TLS-extras, treemap, вёрстка Atlas и др.).

## 2. Нативный Android-слой (`app/android/app/src/main/kotlin/app/avet/`)

- **`AvetService.kt`** — `VpnService` с `foregroundServiceType="specialUse"`, жизненный цикл туннеля и сбор фоновой телеметрии.
- **`MainActivity.kt`** — мост между Flutter и Android API (VPN, уведомления, установка обновлений, переключение иконок-алиасов).
- **`AvetTile.kt`** — плитка быстрых настроек (Quick Settings Tile).
- **`BootReceiver.kt`** — автозапуск после перезагрузки устройства.
- **`Diag.kt`** — диагностическое логирование.

## 3. Go-ядро (`core/`)

`core/build-android.sh` собирает единый `avcore.aar` (пакет `app.avet`) с помощью `github.com/sagernet/gomobile` из `sing-box` `v1.14.4` и обёртки `core/avcore/avcore.go`.

Перед компиляцией `core/patch-singbox.sh` копирует исходники `sing-box` в `core/patched/sing-box` и применяет набор сфокусированных патчей:

| Патч | Назначение |
| :--- | :--- |
| Изоляция истории `site-*` / `ai-*` | В стоковом `sing-box` история пинга общая для всех групп. AVET даёт группам мульти-серверов отдельное хранилище `HistoryStorage`, чтобы проверки отдельных сайтов не сбивали основной автовыбор. |
| `core/smart/` | Умный `urltest` (`urltest_smart.go` + тесты): учитывает скорость, стабильность, привычки пользователя и отличает падение базовой сети от недоступности отдельных серверов. |
| `core/tcpping/` | Быстрая TCP-предпроверка портов для мгновенного отсева недоступных узлов. |
| `core/xhttp/` | Поддержка транспорта XHTTP (включая HTTP/3). |
| `core/pin/` | Проверка TLS-сертификата по SHA-256. |
| `core/timeout/` | Тонкая настройка таймаутов проверок для Wi-Fi и LTE. |
