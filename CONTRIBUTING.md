# Участие в разработке AVET

Спасибо за интерес к проекту!

## Как помочь

- **Сообщения об ошибках:** используйте шаблон *Bug Report* в [Issues](https://github.com/Aramikkk/AVET/issues/new/choose). Обязательно указывайте версию AVET, модель устройства, версию Android, тип сети (Wi-Fi / LTE) и, по возможности, логи без приватных ключей и ссылок подписок.
- **Идеи и обсуждения:** создавайте темы в [Discussions](https://github.com/Aramikkk/AVET/discussions) или используйте шаблон *Feature Request*.
- **Pull Requests:** приветствуются исправления багов, улучшения парсеров подписок, тестов и документации.

## Перед отправкой PR

1. Ознакомьтесь с [docs/BUILDING.md](docs/BUILDING.md) и [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).
2. Убедитесь, что все тесты и линтер проходят локально:
   ```bash
   cd app
   flutter analyze
   flutter test
   ```
3. Если меняли патчи в `core/smart/`, прогоните Go-тесты:
   ```bash
   cd core
   bash ./patch-singbox.sh
   (cd patched/sing-box && go test ./protocol/group/...)
   ```
4. Не добавляйте в коммиты:
   - ключи подписи (`key.properties`, `*.jks`, `*.keystore`);
   - личные ссылки подписок, токены, реальные IP;
   - тяжёлые несжатые скриншоты или сборочные артефакты.
5. Делайте PR атомарным: одна задача — один Pull Request с понятным описанием.
