import 'package:avet/ui/glass.dart';
import 'package:flutter/material.dart';

/// A page of the settings on the glass sheet.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: GlassBackground(
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            8,
            16,
            24 + MediaQuery.viewPaddingOf(context).bottom,
          ),
          children: [
            Row(
              children: [
                if (Navigator.of(context).canPop()) const BackButton(),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    ),
  );
}

/// A word over a block.
class Caption extends StatelessWidget {
  const Caption(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(6, 18, 6, 8),
    child: Text(text, style: TextStyle(color: soft(context), fontSize: 13)),
  );
}

/// A choice of one of a few, in a row that wraps when there is no room.
class Chips<T> extends StatelessWidget {
  const Chips({
    super.key,
    required this.values,
    required this.label,
    required this.value,
    required this.onChanged,
    this.avatar,
  });

  final List<T> values;
  final String Function(T) label;
  final T value;
  final ValueChanged<T> onChanged;
  final Widget? Function(T)? avatar;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(12),
    child: SizedBox(
      width: double.infinity,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final v in values)
            ChoiceChip(
              avatar: avatar?.call(v),
              label: Text(label(v)),
              selected: v == value,
              onSelected: (_) => onChanged(v),
            ),
        ],
      ),
    ),
  );
}

/// One of a list, with a dot.
class Pick extends StatelessWidget {
  const Pick({
    super.key,
    required this.title,
    this.note,
    required this.chosen,
    required this.onTap,
  });

  final String title;
  final String? note;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(
      chosen
          ? Icons.radio_button_checked_rounded
          : Icons.radio_button_off_rounded,
      color: chosen ? accentInk(context) : soft(context),
    ),
    title: Text(title),
    subtitle: note == null ? null : Text(note!),
    onTap: onTap,
  );
}

/// An address typed by hand: taken when "done" is pressed or the field is left.
class Address extends StatefulWidget {
  const Address({
    super.key,
    required this.value,
    required this.hint,
    required this.onDone,
  });

  final String value;
  final String hint;
  final ValueChanged<String> onDone;

  @override
  State<Address> createState() => _AddressState();
}

class _AddressState extends State<Address> {
  late final _text = TextEditingController(text: widget.value);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done() {
    final v = _text.text.trim();
    if (v != widget.value) widget.onDone(v);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(12),
    child: Focus(
      onFocusChange: (has) {
        if (!has) _done();
      },
      child: TextField(
        controller: _text,
        keyboardType: TextInputType.url,
        autocorrect: false,
        onSubmitted: (_) => _done(),
        decoration: InputDecoration(
          hintText: widget.hint,
          border: const OutlineInputBorder(),
        ),
      ),
    ),
  );
}
