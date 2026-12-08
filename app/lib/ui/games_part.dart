part of 'settings_page.dart';

/// The computer's game mode among the routes: the switch, and the games it does not find by itself.
class _Games extends ConsumerWidget {
  const _Games();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(engineProvider.select((e) => e.rules));
    final engine = ref.read(engineProvider.notifier);
    final soft = Palette.soft(isDark(context));
    Future<void> again() async {
      if (ref.read(engineProvider).on) await engine.restart();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _switch(
          context,
          'Игровой режим',
          r.games,
          (v) {
            engine.setRules(r.copyWith(games: v));
            unawaited(again());
          },
          hint: r.global
              ? 'Включён «Глобально»: всё идёт через VPN, игры тоже.'
              : 'Steam, Epic, Battle.net, Riot, EA, Ubisoft и игры из их папок идут напрямую.',
        ),
        for (final file in r.gameFiles)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Paper(
              radius: 14,
              padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      file,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: mono(context, 12),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Убрать',
                    icon: Icon(Icons.close_rounded, size: 18, color: soft),
                    onPressed: () {
                      engine.setRules(
                        r.copyWith(
                          gameFiles: [
                            for (final f in r.gameFiles)
                              if (f != file) f,
                          ],
                        ),
                      );
                      unawaited(again());
                    },
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Добавить свою игру'),
            onPressed: () async {
              final file = await pickProgram();
              if (file == null || file.isEmpty) return;
              final rules = ref.read(engineProvider).rules;
              if (rules.gameFiles.contains(file)) return;
              engine.setRules(
                rules.copyWith(gameFiles: [...rules.gameFiles, file]),
              );
              unawaited(again());
            },
          ),
        ),
        _hint(
          context,
          'Если игра стоит в другой папке: выберите её файл .exe.',
        ),
      ],
    );
  }
}
