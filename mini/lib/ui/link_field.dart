import 'package:avet/ui/glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Where a subscription is put in: its link, links to servers one a line, or a whole config (as in AVET, so several
/// lines are kept), with a button that takes it from the clipboard.
class LinkField extends StatelessWidget {
  const LinkField(this.controller, {super.key});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final kind = MiniLook.now.kind;
    final fill = switch (kind) {
      'sand' => dark ? const Color(0xFF242322) : const Color(0xFFEAE7E2),
      'm3' => dark ? const Color(0xFF1F1F1F) : Colors.white,
      'atlas' => dark ? const Color(0xFF161A22) : Colors.white,
      'studio' => dark ? const Color(0xFF222226) : const Color(0xFFFAF9F6),
      'mosaic' => dark ? const Color(0xFF16161A) : Colors.white,
      _ => (dark ? Colors.white : Colors.white).withValues(
        alpha: dark ? .09 : .72,
      ),
    };
    return TextField(
      controller: controller,
      autocorrect: false,
      keyboardType: TextInputType.multiline,
      minLines: 1,
      maxLines: 4,
      decoration: InputDecoration(
        filled: true,
        fillColor: fill,
        hintText: 'Ссылка, серверы или конфиг',
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: soft(context).withValues(alpha: .28)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: soft(context).withValues(alpha: .24)),
        ),
        suffixIcon: IconButton(
          tooltip: 'Вставить из буфера',
          icon: const Icon(Icons.content_paste_rounded),
          onPressed: () async {
            final data = await Clipboard.getData(Clipboard.kTextPlain);
            final text = data?.text?.trim() ?? '';
            if (text.isNotEmpty) controller.text = text;
          },
        ),
      ),
    );
  }
}
