<div align="center">

<img src="docs/showcase/hero.jpg" alt="AVET: ваш VPN не знает, что вы вышли из дома. AVET знает." width="100%">

# AVET

**VPN-клиент для Android на ядре [sing-box](https://github.com/SagerNet/sing-box), который понимает, в какой сети вы находитесь.**

Отдельные наборы серверов для Wi-Fi и LTE (включая обход белых списков), умный автовыбор и мульти-серверы по приложениям.

[![Версия](https://img.shields.io/github/v/release/Aramikkk/AVET?label=версия&color=2ea44f&style=flat-square)](https://github.com/Aramikkk/AVET/releases/latest)
[![Android 7.0+](https://img.shields.io/badge/Android-7.0%2B-3ddc84?style=flat-square)](#установка)
[![arm64-v8a](https://img.shields.io/badge/ABI-arm64--v8a-555?style=flat-square)](#установка)
[![GPL-3.0](https://img.shields.io/badge/лицензия-GPL--3.0-blue?style=flat-square)](LICENSE)
[![Скачиваний](https://img.shields.io/github/downloads/Aramikkk/AVET/total?label=скачиваний&color=2f6fed&style=flat-square)](https://github.com/Aramikkk/AVET/releases)

**[Скачать APK](https://github.com/Aramikkk/AVET/releases/latest)** · **[Возможности](#ключевые-возможности)** · **[Интерфейс](#интерфейс)** · **[Архитектура](#архитектура)** · **[Сборка](#сборка-из-исходников)** · **[Обсуждения](https://github.com/Aramikkk/AVET/discussions)** · **[English](README.en.md)**

<br>
<img src="docs/home_anim.gif" width="300" alt="Главный экран AVET в стиле Atlas">

</div>

---

## Ключевые возможности

| Возможность | Как это работает в AVET |
| :--- | :--- |
| **Wi-Fi и LTE раздельно** | Два независимых набора серверов и стран. Автоматически распознаёт серверы для мобильных белых списков («обход БС», `LTE Only`, `white-list`, «антиглушилка») и переключается сам при смене сети. У каждой сети своё расписание проверок и пороги переключения. |
| **Умный автовыбор** | Четыре режима: оптимальный, быстрый, стабильный и умный. Учитывает скорость, стабильность и привычки, не тратит батарею на спящие серверы и отличает падение самой сети от отказа серверов. |
| **Мульти-серверы** | Отдельный лучший сервер для YouTube, Telegram, Instagram, ИИ-сервисов и выбранных приложений/сайтов — с независимой историей пинга и разделением по Wi-Fi и LTE. |
| **Стиль Atlas** | Карта маршрута от вашего города до сервера (с отображением точки входа обхода БС), свайп-колода стран, живой график пинга и автоматический замер скорости через VPN и напрямую. |
| **Протоколы и подписки** | VLESS, VMess, Trojan, Shadowsocks, Hysteria/Hysteria2 (с port hopping), WireGuard, REALITY, XHTTP, ECH, SHA-256 pinning, mux, IPv6. Поддержка нескольких подписок (`clash://`, `sing-box://`, `v2rayng://`, `hiddify://`, `sub://`), быстрая TCP-предпроверка портов и докачка подписки через туннель. |
| **Статистика и экономия** | История скорости, пинга и потерь в фоне, карта трафика, топология потоков, блокировка рекламы/фишинга/майнеров, раздача прокси в LAN, Суперлайт, ночной режим, лимит памяти ядра и резервная копия настроек. |

---

## Установка

1. Скачайте `AVET-<версия>-arm64.apk` со страницы [Releases](https://github.com/Aramikkk/AVET/releases/latest) (при желании сверьте контрольную сумму с файлом `.sha256`).
2. Разрешите установку из этого источника и установите приложение (**Android 7.0+**, архитектура **arm64-v8a**).
3. Добавьте подписку или свой сервер. **AVET не содержит встроенных серверов.**

> **Обновления из приложения:** раз в сутки AVET проверяет новые релизы на GitHub (также доступно вручную в *Настройки → О программе*). Перед установкой проверяется контрольная сумма SHA-256.

---

## Интерфейс

По умолчанию используется стиль **Atlas** (на коллажах слева — тёмная тема, справа — светлая).

### Главный экран: Wi-Fi и LTE (обход БС)

Карта с маршрутом до сервера, свайп-колода стран, пинг с графиком, скорость через VPN и напрямую, время в сети, стабильность, активные серверы и мульти-серверы. На мобильной сети отображаются серверы белых списков, а на карте видна точка входа в обход.

<p align="center">
  <img src="docs/showcase/atlas_1_home.jpg" width="85%" alt="Главная на Wi-Fi: тёмная и светлая темы"><br><br>
  <img src="docs/showcase/atlas_1_home_lte.jpg" width="85%" alt="Главная на LTE: тёмная и светлая темы">
</p>

<details>
<summary><b>Статистика, соединения, топология и карта трафика</b></summary>
<br>

- **Статистика** — график скорости и столбики пинга за выбранный период (от минуты до всего времени наблюдения).
- **Соединения** — список приложений и сайтов с фильтром *Все / VPN / Напрямую*, странами и объёмом трафика.
- **Топология** — интерактивная схема маршрутов: выбор приложения подсвечивает его путь.
- **Трафик** — treemap-карта по приложениям: размер плитки = объём, цвет = путь, флаги = страны серверов.

<p align="center">
  <img src="docs/showcase/atlas_2_stats.jpg" width="85%" alt="Статистика"><br><br>
  <img src="docs/showcase/atlas_3_connections.jpg" width="85%" alt="Соединения"><br><br>
  <img src="docs/showcase/atlas_4_topology.jpg" width="85%" alt="Топология"><br><br>
  <img src="docs/showcase/atlas_5_traffic.jpg" width="85%" alt="Карта трафика">
</p>
</details>

<details>
<summary><b>Настройки: подписки, автовыбор, маршрутизация, DNS и темы</b></summary>
<br>

- **Подписки и серверы** — порядок и сроки подписок, отдельные списки стран для Wi-Fi и LTE, цепочки серверов, собственный WireGuard.
- **Автовыбор, маршрутизация, пинг** — режимы выбора и самообучение, правила маршрутизации, методы и таймауты проверок.
- **DNS, экономия, общие** — автовыбор DNS, энергосбережение, блокировка рекламы, раздача прокси, экспорт/импорт настроек.
- **Темы** — 4 стиля, 3 объёма, 7 фонов, акцентные цвета, 8 шрифтов, масштаб текста, простой режим и иконка рабочего стола в цвет акцента.

<p align="center">
  <img src="docs/showcase/settings_subscriptions.jpg" width="90%" alt="Подписки и серверы"><br><br>
  <img src="docs/showcase/settings_auto_routing.jpg" width="90%" alt="Автовыбор, маршрутизация и пинг"><br><br>
  <img src="docs/showcase/settings_general.jpg" width="90%" alt="DNS, экономия и общие"><br><br>
  <img src="docs/showcase/settings_themes.jpg" width="90%" alt="Темы в стилях Glass, Mosaic, Studio и Atlas">
</p>
</details>

<details>
<summary><b>Другие стили оформления (Glass, Mosaic, Studio) и фон Fallen</b></summary>
<br>

Помимо **Atlas** доступны **Glass** (прозрачные блоки), **Mosaic** (крупные плитки и яркий пинг) и **Studio** (наклонные линии и кольцевая кнопка питания), по умолчанию с объёмом **Liquid**. В этих стилях блоки подсвечивают события цветом (высокий пинг, смена страны, переход Wi-Fi/LTE).

<p align="center">
  <img src="docs/showcase/styles.jpg" width="90%" alt="Glass, Mosaic, Studio и Atlas"><br><br>
  <img src="docs/showcase/fallen_1_home.jpg" width="85%" alt="Фон Fallen: тёмная и светлая темы">
</p>
</details>

---

## Архитектура

```text
app/   Flutter + Riverpod UI, подписки, маршрутизация, Kotlin Android VpnService / QS Tile
core/  Go-ядро avcore.aar на базе sing-box v1.14.4 + патчи (smart, tcpping, xhttp, pin, timeout)
tools/ Скрипты генерации showcase-коллажей, логотипа и метаданных релизов
```

Основные расширения поверх `sing-box` в `core/`:
- **Изолированная история мульти-серверов** (`site-*`, `ai-*`) — проверки отдельных сайтов не перезаписывают оценки основного автовыбора.
- **`smart/`** — умный `urltest` с учётом стабильности, истории использования и защитой от падения базовой сети.
- **`tcpping/`** — быстрая TCP-предпроверка доступности порта перед полным хендшейком.
- **`xhttp/`** — поддержка XHTTP (включая HTTP/3).
- **`pin/`** и **`timeout/`** — проверка TLS-сертификатов по SHA-256 и тонкая настройка таймаутов.

Подробнее — в [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

---

## Приватность и разрешения

AVET не собирает аналитику и не привязан ни к одному VPN-провайдеру.

- **VPN и уведомления** — работа туннеля и фонового сервиса (`AvetService`).
- **Примерная геолокация (опционально)** — запрашивается один раз для отображения вашего города на карте Atlas; при отказе город определяется по IP.
- **Сетевые запросы самого клиента:** замер скорости (Cloudflare через VPN / Яндекс напрямую), проверка обновлений (GitHub Releases) и обновление подписок пользователя. Служебный трафик AVET не попадает в пользовательскую статистику.

Полный разбор разрешений из `AndroidManifest.xml` — в [docs/PRIVACY.md](docs/PRIVACY.md).

---

## Сборка из исходников

```bash
# 1. Собрать Go-ядро (Go 1.25+, gomobile, Android NDK, Python 3)
cd core && ./build-android.sh
cp bin/avcore.aar ../app/android/app/libs/avcore.aar

# 2. Запустить тесты и собрать release APK (Flutter 3.38+ / Dart 3.10+)
cd ../app
flutter pub get
flutter test
flutter build apk --release --target-platform android-arm64
```

Подробная инструкция и настройка подписи — в [docs/BUILDING.md](docs/BUILDING.md).

---

## Где тестировалось

AVET разработчик делал для себя и проверял каждую сборку на своём телефоне Samsung Galaxy Z Fold7. Все тесты шли на подписке [Sigma](https://sigmagate.link/). Это не реклама: AVET не привязан ни к какому сервису и работает с подпиской любого провайдера.

---

## История изменений и вклад в проект

- Полный список изменений по версиям: [CHANGELOG.md](CHANGELOG.md).
- Сообщить об ошибке или предложить идею: [Issues](https://github.com/Aramikkk/AVET/issues) / [Discussions](https://github.com/Aramikkk/AVET/discussions).
- Политика безопасности: [SECURITY.md](SECURITY.md) · Участие в разработке: [CONTRIBUTING.md](CONTRIBUTING.md).

---

## Лицензия и благодарности

AVET распространяется под лицензией [GPL-3.0](LICENSE).

- [sing-box](https://github.com/SagerNet/sing-box) (SagerNet), GPL-3.0 — сетевое ядро.
- [Flutter](https://flutter.dev) и [Riverpod](https://riverpod.dev).
- Шрифты JetBrains Mono, IBM Plex Mono, Roboto Mono, Fira Code, Source Code Pro, Manrope, Golos Text, Unbounded и Noto Color Emoji (SIL OFL); Ubuntu Mono (Ubuntu Font Licence).

<sub>Приложение является техническим инструментом для работы с сетью. Соблюдение законов своей страны и правил используемых сервисов остаётся на стороне пользователя. Автор: <a href="https://github.com/Aramikkk">Aramikkk</a> (разработано для личного использования и протестировано на Samsung Galaxy Z Fold7).</sub>
