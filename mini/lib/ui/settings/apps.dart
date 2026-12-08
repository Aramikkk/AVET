import 'package:avet/state/engine.dart';
import 'package:avet/ui/glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef _App = ({String pkg, String label, Uint8List? icon});

/// The apps of the phone with a tick for each: the ones the routing's choice for apps is about.
class AppsPage extends ConsumerStatefulWidget {
  const AppsPage({super.key});

  @override
  ConsumerState<AppsPage> createState() => _AppsPageState();
}

class _AppsPageState extends ConsumerState<AppsPage> {
  static const _channel = MethodChannel('avet/vpn');
  List<_App>? _apps;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var list = <_App>[];
    try {
      final chosen = ref.read(engineProvider).rules.apps.toSet();
      final raw = await _channel.invokeListMethod<Map<Object?, Object?>>(
        'installedApps',
      );
      list = [
        for (final m in raw ?? const <Map<Object?, Object?>>[])
          (
            pkg: '${m['pkg']}',
            label: '${m['label']}',
            icon: m['icon'] as Uint8List?,
          ),
      ];
      // the ticked ones first, as they were when the page was opened
      list.sort((a, b) {
        final c =
            (chosen.contains(a.pkg) ? 0 : 1) - (chosen.contains(b.pkg) ? 0 : 1);
        return c != 0
            ? c
            : a.label.toLowerCase().compareTo(b.label.toLowerCase());
      });
    } catch (_) {}
    if (mounted) setState(() => _apps = list);
  }

  @override
  Widget build(BuildContext context) {
    final r = ref.watch(engineProvider.select((e) => e.rules));
    final engine = ref.read(engineProvider.notifier);
    final chosen = r.apps.toSet();
    final q = _query.toLowerCase();
    final shown = [
      for (final a in _apps ?? const <_App>[])
        if (a.label.toLowerCase().contains(q)) a,
    ];
    return Scaffold(
      body: GlassBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Row(
                  children: [
                    const BackButton(),
                    Expanded(
                      child: TextField(
                        onChanged: (v) => setState(() => _query = v),
                        decoration: const InputDecoration(
                          hintText: 'Поиск приложения',
                          border: InputBorder.none,
                        ),
                      ),
                    ),
                    Text('${chosen.length}'),
                  ],
                ),
              ),
              Expanded(
                child: _apps == null
                    ? const Center(child: CircularProgressIndicator())
                    : ListView.builder(
                        itemCount: shown.length,
                        itemBuilder: (context, i) {
                          final a = shown[i];
                          return CheckboxListTile(
                            secondary: a.icon == null
                                ? const Icon(Icons.android_rounded, size: 32)
                                : Image.memory(
                                    a.icon!,
                                    width: 32,
                                    height: 32,
                                    cacheWidth: 96,
                                    gaplessPlayback: true,
                                  ),
                            title: Text(
                              a.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            value: chosen.contains(a.pkg),
                            onChanged: (v) {
                              final now = {...chosen};
                              v == true ? now.add(a.pkg) : now.remove(a.pkg);
                              engine.setRules(r.copyWith(apps: now.toList()));
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
