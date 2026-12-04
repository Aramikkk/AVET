import 'package:avet/data/home_cities.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/ui/widgets.dart';
import 'package:flutter/material.dart';

/// Opens the choice of the user's own city: "by itself" or one of the list, found by typing.
Future<void> openHomeCity(BuildContext context, Engine engine) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Palette.paper(isDark(context)),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) => _HomeCitySheet(engine: engine),
    );

class _HomeCitySheet extends StatefulWidget {
  const _HomeCitySheet({required this.engine});

  final Engine engine;

  @override
  State<_HomeCitySheet> createState() => _HomeCitySheetState();
}

class _HomeCitySheetState extends State<_HomeCitySheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final ink = Palette.ink(dark);
    final soft = Palette.soft(dark);
    final chosen = Engine.manualCity.value;
    final found = findCities(_query);
    final media = MediaQuery.of(context);

    Widget row(String title, bool on, VoidCallback tap, [String? hint]) =>
        ListTile(
          dense: true,
          title: Text(title, style: mono(context, 14, weight: FontWeight.w800)),
          subtitle: hint == null
              ? null
              : Text(hint, style: mono(context, 11, colour: soft, spacing: 0)),
          trailing: on ? Icon(Icons.check_rounded, color: Palette.red) : null,
          onTap: () {
            tap();
            Navigator.of(context).pop();
          },
        );

    return Padding(
      // (the keyboard does not cover the list)
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SizedBox(
        height: media.size.height * .7 - media.viewInsets.bottom * .4,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 10),
              child: Text(
                'Ваш город',
                style: mono(context, 17, weight: FontWeight.w800),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                style: mono(context, 14, colour: ink),
                decoration: InputDecoration(
                  hintText: 'Найти город',
                  prefixIcon: const Icon(Icons.search_rounded),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.only(bottom: media.padding.bottom + 8),
                children: [
                  if (_query.trim().isEmpty)
                    row(
                      'Определять автоматически',
                      chosen == null,
                      () => widget.engine.setHomeCity(null),
                      'По телефону, а без разрешения по адресу сети',
                    ),
                  for (final c in found)
                    row(
                      c.name,
                      chosen == c.name,
                      () => widget.engine.setHomeCity(c),
                    ),
                  if (found.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(22),
                      child: Text(
                        'Такого города в списке нет: выберите ближайший.',
                        style: mono(context, 12, colour: soft, spacing: 0),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
