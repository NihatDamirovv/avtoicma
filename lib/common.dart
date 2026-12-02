import 'package:flutter/material.dart';

import 'api.dart';
import 'ui.dart';

const inset = EdgeInsets.fromLTRB(20, 10, 20, 20);

String j(Json value, String field) => value[field]?.toString() ?? '';
String keyOf(Json value) => j(value, 'id');
String initials(String name) => name
    .trim()
    .split(RegExp(r'\s+'))
    .where((s) => s.isNotEmpty)
    .take(2)
    .map((s) => s.characters.first.toUpperCase())
    .join();
String dateTimeLabel(Object? value, {bool timeOnly = false}) {
  if (value is! num) return '';
  final date = DateTime.fromMillisecondsSinceEpoch(value.toInt()).toLocal();
  String pad(int n) => n.toString().padLeft(2, '0');
  final time = '${pad(date.hour)}:${pad(date.minute)}';
  return timeOnly
      ? time
      : '${pad(date.day)}.${pad(date.month)}.${date.year}  $time';
}

void notice(BuildContext context, Object message) =>
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message is String ? message : failureText(message)),
      ),
    );

Future<void> attempt(BuildContext context, Future<void> Function() task) async {
  try {
    await task();
  } catch (exception) {
    if (context.mounted) notice(context, exception);
  }
}

class AccountAvatar extends StatelessWidget {
  const AccountAvatar({
    super.key,
    required this.api,
    required this.person,
    this.size = 40,
  });
  final Community api;
  final Json person;
  final double size;
  @override
  Widget build(BuildContext context) {
    final media = j(person, 'avatar');
    final name = j(person, 'name').isEmpty
        ? j(person, 'authorName')
        : j(person, 'name');
    if (media.isEmpty) return Avatar(initials(name), size: size);
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: pale,
      foregroundColor: forest,
      foregroundImage: NetworkImage(
        api.media(media).toString(),
        headers: api.headers,
      ),
      onForegroundImageError: (_, _) {},
      child: Text(
        initials(name),
        style: TextStyle(fontSize: size * .30, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class AsyncPane<T> extends StatelessWidget {
  const AsyncPane({
    super.key,
    required this.future,
    required this.buildData,
    required this.retry,
  });
  final Future<T> future;
  final Widget Function(T) buildData;
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(failureText(snapshot.error!), textAlign: TextAlign.center),
                TextButton(
                  onPressed: retry,
                  child: const Text('Yenidən yoxla'),
                ),
              ],
            ),
          ),
        );
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      return buildData(snapshot.requireData);
    },
  );
}

class Empty extends StatelessWidget {
  const Empty(this.text, {super.key, this.icon = Icons.subject_rounded});
  final String text;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 36),
    child: Column(
      children: [
        Icon(icon, color: muted, size: 29),
        const SizedBox(height: 9),
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: muted, fontSize: 12),
        ),
      ],
    ),
  );
}

Future<bool?> ask(BuildContext context, String title, String description) =>
    showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: Text(description),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Ləğv et'),
          ),
          AppButton('Təsdiqlə', onTap: () => Navigator.pop(dialog, true)),
        ],
      ),
    );

typedef Field = ({
  String key,
  String label,
  int lines,
  TextInputType? keyboard,
});
Field line(
  String key,
  String label, {
  int lines = 1,
  TextInputType? keyboard,
}) => (key: key, label: label, lines: lines, keyboard: keyboard);

Future<bool?> entryDialog(
  BuildContext context, {
  required String title,
  required List<Field> fields,
  Map<String, String> initial = const {},
  String action = 'Yadda saxla',
  List<String> choices = const [],
  String? selected,
  required Future<void> Function(Json) save,
  Future<String?> Function()? attach,
}) => showDialog<bool>(
  context: context,
  builder: (_) => EntryDialog(
    title: title,
    fields: fields,
    initial: initial,
    action: action,
    choices: choices,
    selected: selected,
    save: save,
    attach: attach,
  ),
);

class EntryDialog extends StatefulWidget {
  const EntryDialog({
    super.key,
    required this.title,
    required this.fields,
    required this.initial,
    required this.action,
    required this.choices,
    required this.selected,
    required this.save,
    this.attach,
  });
  final String title, action;
  final List<Field> fields;
  final List<String> choices;
  final String? selected;
  final Map<String, String> initial;
  final Future<void> Function(Json) save;
  final Future<String?> Function()? attach;
  @override
  State<EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends State<EntryDialog> {
  late final controls = {
    for (final field in widget.fields)
      field.key: TextEditingController(text: widget.initial[field.key]),
  };
  late String? choice = widget.selected ?? widget.choices.firstOrNull;
  String? media, error;
  bool busy = false;
  @override
  void dispose() {
    for (final control in controls.values) {
      control.dispose();
    }
    super.dispose();
  }

  Future<void> run({bool photo = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (photo) {
        final picked = await widget.attach!();
        if (mounted && picked != null) setState(() => media = picked);
      } else {
        await widget.save({
          for (final entry in controls.entries)
            entry.key: entry.value.text.trim(),
          if (choice != null) 'choice': choice,
          if (media != null) 'media': media,
        });
        if (mounted) Navigator.pop(context, true);
      }
    } catch (exception) {
      if (mounted) setState(() => error = failureText(exception));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ComposerPanel(
    title: widget.title,
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.choices.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: DropdownButtonFormField<String>(
                initialValue: choice,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Kateqoriya'),
                items: [
                  for (final label in widget.choices)
                    DropdownMenuItem(value: label, child: Text(label)),
                ],
                onChanged: busy ? null : (value) => choice = value,
              ),
            ),
          for (final field in widget.fields)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: TextField(
                controller: controls[field.key],
                maxLines: field.lines,
                keyboardType: field.keyboard,
                style: const TextStyle(fontSize: 14),
                decoration: InputDecoration(
                  labelText: field.label,
                  alignLabelWithHint: true,
                ),
              ),
            ),
          if (widget.attach != null)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(62),
                backgroundColor: pale,
                side: BorderSide.none,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              onPressed: busy ? null : () => run(photo: true),
              icon: Icon(
                media == null
                    ? Icons.add_photo_alternate_outlined
                    : Icons.check,
              ),
              label: Text(
                media == null ? 'Foto əlavə et' : 'Foto əlavə olundu',
              ),
            ),
          if (error != null)
            Text(error!, style: const TextStyle(color: burnt, fontSize: 11)),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context, false),
        child: const Text('Ləğv et'),
      ),
      if (busy)
        const Padding(
          padding: EdgeInsets.all(5),
          child: SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        )
      else
        AppButton(widget.action, onTap: run),
    ],
  );
}

Future<bool?> reportDialog(
  BuildContext context,
  Community api,
  String kind,
  Object? target,
) => entryDialog(
  context,
  title: 'Şikayət et',
  fields: [line('reason', 'Səbəb', lines: 3)],
  action: 'Göndər',
  save: (data) async {
    await api.object(
      'POST',
      '/reports',
      data: {
        'kind': kind,
        'target': target.toString(),
        'reason': data['reason'],
      },
    );
  },
);

/// Shared editor surface for posts, clubs, listings and profile details.
class ComposerPanel extends StatelessWidget {
  const ComposerPanel({
    super.key,
    required this.title,
    required this.content,
    required this.actions,
  });
  final String title;
  final Widget content;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    final icon = title.contains('Klub')
        ? Icons.groups_rounded
        : title.contains('Görüş')
        ? Icons.event_rounded
        : title.contains('elan') || title.contains('xidmət')
        ? Icons.storefront_rounded
        : title.contains('Profil')
        ? Icons.person_outline_rounded
        : Icons.edit_note_rounded;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      backgroundColor: paper,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),
              decoration: const BoxDecoration(color: forest),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: lime,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(icon, color: forest, size: 27),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 6),
                child: content,
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: stroke)),
              ),
              child: Wrap(
                alignment: WrapAlignment.end,
                runSpacing: 8,
                children: [
                  for (final action in actions)
                    Padding(
                      padding: const EdgeInsets.only(left: 10),
                      child: action,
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
