import 'package:avet/data/donation.dart';
import 'package:avet/ui/glass.dart';
import 'package:avet/ui/settings/parts.dart';
import 'package:avet/ui/toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The same cards as AVET's "Поблагодарить разработчика".
class ThanksPage extends StatelessWidget {
  const ThanksPage({super.key});

  @override
  Widget build(BuildContext context) => SettingsPage(
    title: 'Спасибо',
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(6, 0, 6, 12),
        child: Text(
          'Приложение бесплатное, без рекламы. Поддержать разработку можно переводом на карту. Добровольно, ничего не открывает.',
          style: TextStyle(color: soft(context)),
        ),
      ),
      for (final card in donationCards) ...[
        GlassCard(
          children: [
            ListTile(
              title: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  formatCardNumber(card.number),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              subtitle: Text('${card.bank} · ${card.holder}'),
              trailing: IconButton(
                tooltip: 'Скопировать номер',
                icon: const Icon(Icons.copy_rounded),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: card.number));
                  toast('Номер карты скопирован');
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
      ],
    ],
  );
}
