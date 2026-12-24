part of 'settings_page.dart';

/// Export and import of settings (and optionally subscriptions) via `.avet` file or clipboard.
class _Backup extends ConsumerStatefulWidget {
  const _Backup();

  @override
  ConsumerState<_Backup> createState() => _BackupState();
}

class _BackupState extends ConsumerState<_Backup> {
  bool _includeSubs = false;
  bool _busy = false;

  Future<void> _importRaw(String? raw, {required String emptyMessage}) async {
    if (raw == null || raw.trim().isEmpty) {
      toast(emptyMessage);
      return;
    }
    final parsed = EngineBackup.parseBackupJson(raw);
    if (parsed == null) {
      toast('Не удалось прочитать копию настроек AVET');
      return;
    }
    if (!mounted) return;
    final subCount = parsed.subs.length;
    final ok = await showDialog<bool>(
      animationStyle: sheetMotion,
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Восстановить копию?'),
        content: Text(
          subCount > 0
              ? 'Текущие настройки будут заменены. Новые подписки из копии ($subCount) будут добавлены. WireGuard не меняется.'
              : 'Текущие настройки будут заменены. Подписки и WireGuard не меняются.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Заменить'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final added = await ref.read(engineProvider.notifier).importBackup(raw);
    toast(
      added > 0
          ? 'Настройки возвращены · добавлено подписок: $added'
          : 'Настройки возвращены',
    );
  }

  @override
  Widget build(BuildContext context) {
    final engine = ref.read(engineProvider.notifier);
    return _Sub(
      title: 'Резервная копия',
      children: [
        Text(
          'Сохраните настройки в файл .avet или скопируйте текстом для переноса на другое устройство. Пароли и ключи WireGuard никогда не включаются.',
          style: desc(context, 11.5),
        ),
        const SizedBox(height: 12),
        _switch(
          context,
          'Включая подписки',
          _includeSubs,
          (v) => setState(() => _includeSubs = v),
          hint:
              'Добавит ссылки подписок, их имена и настройки стран. Кэш серверов для ссылок не сохраняется.',
        ),
        const SizedBox(height: 14),
        _BigButton(
          label: 'Сохранить в файл .avet',
          icon: Icons.download_rounded,
          onTap: _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  try {
                    final out = await engine.exportBackupToFile(
                      includeSubs: _includeSubs,
                    );
                    if (out == 'ok') {
                      toast('Сохранено в Загрузки');
                    } else {
                      toast('Не удалось сохранить файл');
                    }
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
        ),
        const SizedBox(height: 10),
        _BigButton(
          label: 'Загрузить из файла .avet',
          icon: Icons.upload_file_rounded,
          onTap: _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  try {
                    final raw = await engine.pickBackupContent();
                    if (raw == null) return;
                    await _importRaw(
                      raw,
                      emptyMessage: 'Файл пустой или не выбран',
                    );
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
        ),
        const SizedBox(height: 10),
        _BigButton(
          label: 'Скопировать текстом',
          icon: Icons.copy_rounded,
          onTap: () async {
            final text = engine.exportBackupJson(includeSubs: _includeSubs);
            await Clipboard.setData(ClipboardData(text: text));
            toast(
              _includeSubs
                  ? 'Настройки и подписки скопированы'
                  : 'Настройки скопированы',
            );
          },
        ),
        const SizedBox(height: 10),
        _BigButton(
          label: 'Вставить из буфера',
          icon: Icons.content_paste_rounded,
          onTap: () async {
            final data = await Clipboard.getData(Clipboard.kTextPlain);
            await _importRaw(
              data?.text,
              emptyMessage: 'В буфере нет настроек AVET',
            );
          },
        ),
      ],
    );
  }
}
