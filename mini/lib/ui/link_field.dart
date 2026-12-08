import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Where a subscription is put in: its link, links to servers one a line, or a whole config (as in AVET, so several
/// lines are kept), with a button that takes it from the clipboard.
class LinkField extends StatelessWidget {
  const LinkField(this.controller, {super.key});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    autocorrect: false,
    keyboardType: TextInputType.multiline,
    minLines: 1,
    maxLines: 4,
    decoration: InputDecoration(
      hintText: 'Ссылка, серверы или конфиг',
      border: const OutlineInputBorder(),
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
