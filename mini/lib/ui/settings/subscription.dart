import 'dart:async';

import 'package:avet/state/engine.dart';
import 'package:avet/ui/glass.dart';
import 'package:avet/ui/link_field.dart';
import 'package:avet/ui/settings/parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The subscriptions: added by their link or as pasted servers, loaded again, removed. A link is never shown (it is a key).
class SubscriptionPage extends ConsumerStatefulWidget {
  const SubscriptionPage({super.key});

  @override
  ConsumerState<SubscriptionPage> createState() => _SubscriptionPageState();
}

class _SubscriptionPageState extends ConsumerState<SubscriptionPage> {
  final _link = TextEditingController();

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  void _add() {
    final url = _link.text.trim();
    if (url.isEmpty) return;
    FocusScope.of(context).unfocus();
    _link.clear();
    unawaited(ref.read(engineProvider.notifier).updateSubscription(url));
  }

  Future<void> _remove(SubInfo x) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Удалить подписку?'),
        content: Text(x.name),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Нет'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (yes == true && mounted) {
      ref.read(engineProvider.notifier).removeSubscription(x.url);
    }
  }

  @override
  Widget build(BuildContext context) {
    final subs = ref.watch(engineProvider.select((e) => e.subs));
    final updating = ref.watch(engineProvider.select((e) => e.updating));
    final engine = ref.read(engineProvider.notifier);
    return SettingsPage(
      title: 'Подписка',
      children: [
        if (subs.isNotEmpty)
          GlassCard(
            children: [
              for (final x in subs)
                ListTile(
                  title: Text(x.name),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Обновить',
                        onPressed: updating.contains(x.url)
                            ? null
                            : () => unawaited(engine.updateSubscription(x.url)),
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                      IconButton(
                        tooltip: 'Удалить',
                        onPressed: () => unawaited(_remove(x)),
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        const Caption('Добавить'),
        LinkField(_link),
        const SizedBox(height: 12),
        FilledButton(onPressed: _add, child: const Text('Добавить')),
      ],
    );
  }
}
