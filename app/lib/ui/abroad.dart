/// The user outside Russia: where they say they are, and the home screen's offer to change the routes.
library;

import 'dart:async';

import 'package:avet/data/countries.dart';
import 'package:avet/state/engine.dart';
import 'package:avet/ui/pixel_flag.dart';
import 'package:avet/ui/settings_page.dart' show desc;
import 'package:avet/ui/soft_ui.dart';
import 'package:avet/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The row at the top of the routing page: the country, and how it stands to the phone's network.
class LandRow extends ConsumerWidget {
  const LandRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final land = ref.watch(engineProvider.select((e) => e.rules.land));
    final soft = Palette.soft(isDark(context));
    return ValueListenableBuilder<String>(
      valueListenable: Engine.netCountry,
      builder: (context, net, _) {
        final here = countryOf(land.isEmpty ? 'RU' : land);
        final hint = net == here.code
            ? 'Совпадает с сетью телефона'
            : net.isEmpty
            ? 'От страны зависят маршруты'
            : 'Сеть телефона: ${countryOf(net).name}';
        return Paper(
          radius: 16,
          padding: EdgeInsets.zero,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => openLand(context, ref.read(engineProvider.notifier)),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 13, 10, 13),
                child: Row(
                  children: [
                    FlagMark(here.flag, 30),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            here.name,
                            style: mono(context, 15, weight: FontWeight.w800),
                          ),
                          const SizedBox(height: 3),
                          Text(hint, style: desc(context, 11.5)),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: soft),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// What the routes do outside Russia.
class AbroadNote extends StatelessWidget {
  const AbroadNote({required this.land, super.key});

  final String land;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: Engine.noRussia,
    builder: (context, none, _) => _box(context, none),
  );

  Widget _box(BuildContext context, bool none) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Palette.red.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        none
            ? 'Нет рабочего сервера в России: российское сейчас идёт напрямую. Нужен обычный (не БС) сервер, который выходит в России.'
            : closedCountries.containsKey(land)
            ? 'Всё идёт через VPN, сайты .${closedCountries[land]!.first} напрямую. Российское идёт через сервер в России.'
            : 'Всё идёт напрямую. Российские приложения, банки и сайты .ru идут через VPN-сервер в России.',
        style: mono(context, 13, weight: FontWeight.w700, spacing: 0),
      ),
    ),
  );
}

/// The choice of the country, found by typing; the one of the phone's network comes second, after Russia.
Future<void> openLand(BuildContext context, Engine engine) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Palette.paper(isDark(context)),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) => LandSheet(
        chosen: engine.land.isEmpty ? 'RU' : engine.land,
        onChosen: (code) => unawaited(engine.setLand(code)),
      ),
    );

class LandSheet extends StatefulWidget {
  const LandSheet({required this.chosen, required this.onChosen, super.key});

  final String chosen;
  final ValueChanged<String> onChosen;

  @override
  State<LandSheet> createState() => _LandSheetState();
}

class _LandSheetState extends State<LandSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final ink = Palette.ink(dark);
    final media = MediaQuery.of(context);
    final net = Engine.netCountry.value;
    final found = findCountries(_query);
    final list = _query.trim().isNotEmpty || net.isEmpty || net == 'RU'
        ? found
        : [
            countries.first,
            countryOf(net),
            for (final c in found.skip(1))
              if (c.code != net) c,
          ];
    return Padding(
      // (the keyboard does not cover the list)
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SizedBox(
        height: media.size.height * .75 - media.viewInsets.bottom * .4,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 10),
              child: Text(
                'Где вы находитесь',
                style: mono(context, 17, weight: FontWeight.w800),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                style: mono(context, 14, colour: ink),
                decoration: InputDecoration(
                  hintText: 'Поиск страны',
                  prefixIcon: const Icon(Icons.search_rounded),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                padding: EdgeInsets.fromLTRB(
                  16,
                  0,
                  16,
                  media.padding.bottom + 8,
                ),
                itemCount: list.length,
                itemBuilder: (context, i) {
                  final c = list[i];
                  final on = c.code == widget.chosen;
                  final hint = c.code == net
                      ? 'вы здесь, по сети телефона'
                      : c.code == 'RU'
                      ? 'заблокированное через VPN'
                      : closedCountries.containsKey(c.code)
                      ? 'всё через VPN'
                      : null;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: DecoratedBox(
                      decoration: Palette.style == 4
                          ? SoftTokens.raisedDeco(
                              dark,
                              radius: 18,
                              borderColor: on ? Palette.red : null,
                              borderWidth: 1.6,
                            )
                          : const BoxDecoration(),
                      child: Material(
                        color: Palette.style == 4
                            ? Colors.transparent
                            : ink.withValues(alpha: .04),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            Palette.style == 4 ? 18 : 16,
                          ),
                          side: Palette.style == 4
                              ? BorderSide.none
                              : BorderSide(
                                  color: on
                                      ? Palette.red
                                      : ink.withValues(alpha: .1),
                                  width: on ? 2 : 1,
                                ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                        onTap: () {
                          Navigator.of(context).pop();
                          widget.onChosen(c.code);
                        },
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 56),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                FlagMark(c.flag, 28),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        c.name,
                                        style: mono(
                                          context,
                                          14.5,
                                          weight: FontWeight.w800,
                                        ),
                                      ),
                                      if (hint != null)
                                        Text(hint, style: desc(context, 11)),
                                    ],
                                  ),
                                ),
                                if (on)
                                  Icon(Icons.check_rounded, color: Palette.red),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The card over the home screen when the phone's network is of another country than the routes are made for.
class AbroadOffer extends ConsumerWidget {
  const AbroadOffer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (ready, land, on, asked) = ref.watch(
      engineProvider.select(
        (e) => (e.ready, e.rules.land, e.rules.landOn, e.rules.landAsked),
      ),
    );
    return ValueListenableBuilder<String>(
      valueListenable: Engine.netCountry,
      builder: (context, net, _) {
        final offer = offerFor(net: net, land: land, on: on, asked: asked);
        if (!ready || offer == null) return const SizedBox.shrink();
        return OfferCard(
          net: net,
          back: offer == Offer.back,
          onYes: () =>
              unawaited(ref.read(engineProvider.notifier).setLand(net)),
          onNo: () => ref.read(engineProvider.notifier).declineLand(),
        );
      },
    );
  }
}

enum Offer { away, back }

/// What the home screen offers: the routes for abroad, those for Russia again, or nothing.
/// Nothing to a user who switched the country's routes off.
Offer? offerFor({
  required String net,
  required String land,
  required bool on,
  required String asked,
}) {
  if (net.isEmpty || net == asked || (land.isNotEmpty && !on)) return null;
  if (net == (land.isEmpty ? 'RU' : land)) return null;
  if (net == 'RU') return Offer.back;
  // (from one open country to another the routes are the same)
  if (land.isEmpty) return Offer.away;
  return closedCountries.containsKey(net) || closedCountries.containsKey(land)
      ? Offer.away
      : null;
}

class OfferCard extends StatelessWidget {
  const OfferCard({
    required this.net,
    required this.back,
    required this.onYes,
    required this.onNo,
    super.key,
  });

  final String net;
  final bool back;
  final VoidCallback onYes;
  final VoidCallback onNo;

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final ink = Palette.ink(dark);
    final here = countryOf(net);
    Widget button(String text, Color fill, Color colour, VoidCallback tap) =>
        Material(
          color: fill,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: tap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
              child: Text(
                text,
                style: mono(
                  context,
                  13,
                  colour: colour,
                  weight: FontWeight.w800,
                  spacing: 0,
                ),
              ),
            ),
          ),
        );
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: DecoratedBox(
          decoration: Palette.style == 4
              ? SoftTokens.raisedDeco(
                  dark,
                  radius: 26,
                  strong: true,
                  borderColor: Palette.red.withValues(alpha: .55),
                  borderWidth: 1.4,
                )
              : const BoxDecoration(),
          child: Material(
            color: Palette.style == 4
                ? Colors.transparent
                : (dark ? const Color(0xFF1B1E24) : Colors.white),
            elevation: Palette.style == 4 ? 0 : 12,
            shadowColor: Colors.black54,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Palette.style == 4 ? 26 : 22),
              side: Palette.style == 4
                  ? BorderSide.none
                  : BorderSide(color: Palette.red, width: 1.5),
            ),
            child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    FlagMark(here.flag, 28),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Похоже, вы ${here.inName}',
                        style: mono(context, 15.5, weight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  back
                      ? 'Вернуть обычные маршруты: заблокированное через VPN?'
                      : closedCountries[net] != null
                      ? 'Пустить всё через VPN, а сайты .${closedCountries[net]!.first} напрямую?'
                      : 'Пустить всё напрямую, а российские приложения и банки через Россию?',
                  style: desc(context, 13),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    button(
                      'Изменить маршруты',
                      Palette.red,
                      Colors.white,
                      onYes,
                    ),
                    button('Не сейчас', ink.withValues(alpha: .07), ink, onNo),
                  ],
                ),
              ],
            ),
          ),
        ),
        ),
      ),
    );
  }
}
