import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import 'api.dart';
import 'common.dart';
import 'media.dart';
import 'ui.dart';

void openDirect(
  BuildContext context,
  Community api,
  Json person, {
  Json? story,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => DirectScreen(api: api, person: person, story: story),
  ),
);

class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key, required this.api});
  final Community api;
  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  late Future<List<Json>> entries = widget.api.list('/dm');
  void reload() => setState(() {
    entries = widget.api.list('/dm');
  });
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Şəxsi mesajlar')),
    body: AsyncPane(
      future: entries,
      retry: reload,
      buildData: (items) => RefreshIndicator(
        onRefresh: () async {
          reload();
          try {
            await entries;
          } catch (_) {}
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: inset,
          children: [
            if (items.isEmpty)
              const Empty(
                'Hekayədən, profildən və ya elandan şəxsi söhbət başlada bilərsən.',
                icon: Icons.forum_outlined,
              ),
            for (final person in items)
              ListTile(
                leading: AccountAvatar(api: widget.api, person: person),
                title: Text(j(person, 'name')),
                subtitle: Text(j(person, 'car')),
                trailing: Text(
                  dateTimeLabel(person['updated'], timeOnly: true),
                  style: const TextStyle(color: muted, fontSize: 10),
                ),
                onTap: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          DirectScreen(api: widget.api, person: person),
                    ),
                  );
                  if (mounted) reload();
                },
              ),
          ],
        ),
      ),
    ),
  );
}

class DirectScreen extends StatelessWidget {
  const DirectScreen({
    super.key,
    required this.api,
    required this.person,
    this.story,
  });
  final Community api;
  final Json person;
  final Json? story;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Row(
        children: [
          AccountAvatar(api: api, person: person, size: 35),
          const SizedBox(width: 7),
          Expanded(
            child: Text(j(person, 'name'), overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    ),
    body: SafeArea(
      top: false,
      child: Conversation(api: api, path: '/dm/${keyOf(person)}', story: story),
    ),
  );
}

class Conversation extends StatefulWidget {
  const Conversation({
    super.key,
    required this.api,
    required this.path,
    this.story,
    this.header,
  });
  final Community api;
  final String path;
  final Json? story;
  final Widget? header;
  @override
  State<Conversation> createState() => _ConversationState();
}

class _ConversationState extends State<Conversation>
    with WidgetsBindingObserver {
  Community get api => widget.api;
  final input = TextEditingController();
  final scroll = ScrollController();
  final recorder = AudioRecorder();
  List<Json> items = [];
  Timer? polling, recordingLimit;
  StreamSubscription<Json>? events;
  Directory? recordFolder;
  Json? replying, story;
  bool active = true,
      loading = true,
      pollingNow = false,
      busy = false,
      recording = false,
      history = false,
      more = true;
  String? error;

  @override
  void initState() {
    super.initState();
    story = widget.story;
    WidgetsBinding.instance.addObserver(this);
    unawaited(refresh());
    events = api.events.listen((event) {
      if (mounted && event['kind'] == 'chat' && event['path'] == widget.path) {
        unawaited(refresh());
      }
    });
    polling = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!api.liveConnected &&
          active &&
          mounted &&
          ModalRoute.of(context)?.isCurrent != false) {
        unawaited(refresh());
      }
    });
  }

  @override
  void dispose() {
    polling?.cancel();
    unawaited(events?.cancel());
    recordingLimit?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    input.dispose();
    scroll.dispose();
    final temp = recordFolder;
    unawaited(
      recorder
          .dispose()
          .whenComplete(() async {
            if (temp != null && await temp.exists()) {
              await temp.delete(recursive: true);
            }
          })
          .catchError((Object _) {}),
    );
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    if (active) unawaited(refresh());
    if (!active && recording) unawaited(voice(cancel: true));
  }

  Future<void> refresh() async {
    if (!mounted || pollingNow) return;
    pollingNow = true;
    try {
      final rows = await api.list(widget.path);
      if (!mounted) return;
      final follow = !scroll.hasClients || scroll.position.extentAfter < 125;
      final changed = rows.lastOrNull?['id'] != items.lastOrNull?['id'];
      setState(() {
        if (history && rows.isNotEmpty) {
          final lower = rows.first['id'] as int;
          items = [
            ...items.where((item) => (item['id'] as int) < lower),
            ...rows,
          ];
        } else {
          items = rows;
          more = rows.length >= 70;
        }
        error = null;
        loading = false;
      });
      if (follow && changed) bottom();
    } catch (exception) {
      if (mounted) {
        setState(() {
          loading = false;
          error = failureText(exception);
        });
      }
    } finally {
      pollingNow = false;
    }
  }

  Future<void> older() async {
    if (items.isEmpty || !more || pollingNow) return;
    pollingNow = true;
    try {
      final rows = await api.list(
        widget.path,
        query: {'before': keyOf(items.first)},
      );
      if (mounted) {
        setState(() {
          history = true;
          more = rows.length >= 70;
          items = [...rows, ...items];
        });
      }
    } catch (exception) {
      if (mounted) notice(context, exception);
    } finally {
      pollingNow = false;
    }
  }

  void bottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && scroll.hasClients) {
      scroll.animateTo(
        scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 170),
        curve: Curves.easeOut,
      );
    }
  });

  Future<void> send(Json data) async {
    await api.object(
      'POST',
      widget.path,
      data: {
        ...data,
        if (story != null) 'story': keyOf(story!),
        if (replying != null) 'reply': replying!['id'],
      },
    );
    if (!mounted) return;
    setState(() {
      story = null;
      replying = null;
    });
    await refresh();
    bottom();
  }

  Future<void> handle(Future<void> Function() work) async {
    if (!mounted || busy) return;
    setState(() => busy = true);
    try {
      await work();
    } catch (exception) {
      if (mounted) notice(context, exception);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> sendText() async {
    final text = input.text.trim();
    if (text.isEmpty || recording) return;
    await handle(() async {
      await send({'body': text});
      if (mounted && input.text.trim() == text) input.clear();
    });
  }

  Future<void> attach() async {
    final chosen = await attachmentMenu(context);
    if (chosen == null || !mounted || recording) return;
    await handle(() async {
      final tools = MediaTools(api);
      if (chosen == Attachment.location) {
        if (await ask(
              context,
              'Cari konumu paylaş',
              'Konumu bu söhbətin iştirakçıları görə biləcək.',
            ) ==
            true) {
          await send({'location': await currentPoint()});
        }
        return;
      }
      final media = chosen == Attachment.photo || chosen == Attachment.camera
          ? await tools.photo(source: sourceFor(chosen))
          : (await tools.video(source: sourceFor(chosen)))?.id;
      if (media != null) await send({'media': media});
    });
  }

  Future<void> voice({bool cancel = false}) async {
    await handle(() async {
      if (recording) {
        recordingLimit?.cancel();
        final path = cancel ? null : await recorder.stop();
        if (cancel) await recorder.cancel();
        if (mounted) setState(() => recording = false);
        try {
          if (path != null) {
            final file = File(path);
            if (await file.length() > maxAudio) {
              throw const ApiError('Səsli mesaj çox böyükdür.');
            }
            final media = await api.upload(
              await file.readAsBytes(),
              'audio/mp4',
            );
            await send({'media': media});
          }
        } finally {
          final folder = recordFolder;
          recordFolder = null;
          if (folder != null && await folder.exists()) {
            await folder.delete(recursive: true);
          }
        }
        return;
      }
      if (cancel) return;
      if (!await recorder.hasPermission()) {
        throw const ApiError('Mikrofon icazəsini aktivləşdir.');
      }
      final temp = await getTemporaryDirectory();
      recordFolder = await temp.createTemp('avto-rec-');
      final path = recordFolder!.uri.resolve('voice.m4a').toFilePath();
      await recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          numChannels: 1,
          sampleRate: 24000,
          bitRate: 48000,
        ),
        path: path,
      );
      if (mounted) {
        setState(() => recording = true);
        recordingLimit = Timer(
          const Duration(minutes: 2),
          () => unawaited(voice()),
        );
      }
    });
  }

  Future<void> options(Json item) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.reply),
              title: const Text('Cavabla'),
              onTap: () => Navigator.pop(sheet, 'reply'),
            ),
            if (item['author'] == api.self)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Sil'),
                onTap: () => Navigator.pop(sheet, 'delete'),
              )
            else
              ListTile(
                leading: const Icon(Icons.flag_outlined),
                title: const Text('Şikayət et'),
                onTap: () => Navigator.pop(sheet, 'report'),
              ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'reply') setState(() => replying = item);
    if (action == 'report') {
      await reportDialog(context, api, 'message', item['id']);
      return;
    }
    if (action == 'delete' &&
        await ask(context, 'Mesajı sil', 'Bu mesaj söhbətdən silinsin?') ==
            true &&
        context.mounted) {
      await handle(() async {
        await api.object('DELETE', '${widget.path}/${keyOf(item)}');
        if (mounted) {
          setState(() => items.removeWhere((row) => row['id'] == item['id']));
          await refresh();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(18, 7, 18, 7),
                children: [
                  if (widget.header != null) widget.header!,
                  if (error != null)
                    TextButton(onPressed: refresh, child: Text(error!)),
                  if (error == null && items.isEmpty)
                    const Empty(
                      'İlk mesajı göndər.',
                      icon: Icons.chat_bubble_outline,
                    ),
                  if (more && items.isNotEmpty)
                    TextButton(
                      onPressed: older,
                      child: const Text('Əvvəlki mesajları göstər'),
                    ),
                  for (final item in items)
                    MessageBubble(
                      key: ValueKey(item['id']),
                      api: api,
                      item: item,
                      onOptions: () => options(item),
                    ),
                ],
              ),
      ),
      if (story != null || replying != null)
        Container(
          margin: const EdgeInsets.fromLTRB(17, 0, 17, 5),
          padding: const EdgeInsets.only(left: 10),
          decoration: cardStyle(color: pale, radius: 11),
          child: Row(
            children: [
              const Icon(Icons.reply, size: 17, color: forest),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  story != null
                      ? 'Hekayəyə cavab · ${j(story!, 'area')}'
                      : '${j(replying!, 'authorName')} · ${messageSummary(replying!)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10, color: muted),
                ),
              ),
              IconButton(
                onPressed: () => setState(() {
                  story = null;
                  replying = null;
                }),
                icon: const Icon(Icons.close, size: 17),
                tooltip: 'Cavabı bağla',
              ),
            ],
          ),
        ),
      if (busy) const LinearProgressIndicator(minHeight: 2),
      Padding(
        padding: const EdgeInsets.fromLTRB(13, 4, 13, 8),
        child: recording
            ? Row(
                children: [
                  const Icon(Icons.fiber_manual_record, color: burnt, size: 15),
                  const SizedBox(width: 7),
                  const Expanded(
                    child: Text('Səs yazılır…', style: TextStyle(fontSize: 12)),
                  ),
                  IconButton(
                    onPressed: busy ? null : () => voice(cancel: true),
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'Səsi sil',
                  ),
                  IconButton.filled(
                    onPressed: busy ? null : () => voice(),
                    icon: const Icon(Icons.send_rounded, size: 19),
                    tooltip: 'Səsi göndər',
                  ),
                ],
              )
            : Row(
                children: [
                  IconButton.outlined(
                    onPressed: busy ? null : attach,
                    icon: const Icon(Icons.add, size: 22),
                    tooltip: 'Foto, video və konum',
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: InputBox(
                      'Mesaj yaz…',
                      icon: Icons.chat_bubble_outline,
                      controller: input,
                      onSubmitted: (_) => sendText(),
                    ),
                  ),
                  const SizedBox(width: 5),
                  ValueListenableBuilder(
                    valueListenable: input,
                    builder: (_, value, _) {
                      final has = value.text.trim().isNotEmpty;
                      return IconButton.filled(
                        onPressed: busy ? null : (has ? sendText : voice),
                        icon: Icon(
                          has ? Icons.send_rounded : Icons.mic_none_rounded,
                          size: 20,
                        ),
                        tooltip: has ? 'Göndər' : 'Səsli mesaj',
                      );
                    },
                  ),
                ],
              ),
      ),
    ],
  );
}

String messageSummary(Json value) => j(value, 'body').isNotEmpty
    ? j(value, 'body')
    : value['lat'] != null
    ? 'Konum'
    : j(value, 'type').startsWith('video/')
    ? 'Video'
    : j(value, 'type').startsWith('audio/')
    ? 'Səsli mesaj'
    : 'Foto';

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.api,
    required this.item,
    required this.onOptions,
  });
  final Community api;
  final Json item;
  final VoidCallback onOptions;
  @override
  Widget build(BuildContext context) {
    final own = item['author'] == api.self;
    final type = j(item, 'type');
    final media = j(item, 'media');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: own
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!own) ...[
            AccountAvatar(api: api, person: item, size: 27),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: GestureDetector(
              onLongPress: onOptions,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 255),
                decoration: cardStyle(
                  color: own ? lime : Colors.white,
                  radius: 13,
                ),
                padding: const EdgeInsets.fromLTRB(10, 7, 10, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!own)
                      Text(
                        j(item, 'authorName'),
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    if (item['story'] != null)
                      const Text(
                        'Hekayəyə cavab',
                        style: TextStyle(fontSize: 9, color: muted),
                      ),
                    if (item['reply'] != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '${j(item, 'replyName')} · ${j(item, 'replyBody').isEmpty ? 'Qoşma' : j(item, 'replyBody')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 9, color: muted),
                        ),
                      ),
                    if (j(item, 'body').isNotEmpty)
                      Text(
                        j(item, 'body'),
                        style: const TextStyle(fontSize: 11, height: 1.45),
                      ),
                    if (item['lat'] is num && item['lng'] is num)
                      TextButton.icon(
                        onPressed: () => openPoint(
                          context,
                          item['lat'] as num,
                          item['lng'] as num,
                        ),
                        icon: const Icon(Icons.place_outlined, size: 15),
                        label: const Text('Konumu xəritədə aç'),
                      ),
                    if (media.isNotEmpty && type.startsWith('image/'))
                      ClipRRect(
                        borderRadius: BorderRadius.circular(9),
                        child: GestureDetector(
                          onTap: () => openMedia(context, api, media, type),
                          child: ProtectedPhoto(
                            api: api,
                            id: media,
                            height: 136,
                          ),
                        ),
                      ),
                    if (media.isNotEmpty && type.startsWith('video/'))
                      TextButton.icon(
                        onPressed: () => openMedia(context, api, media, type),
                        icon: const Icon(Icons.play_circle_outline),
                        label: const Text('Videoya bax'),
                      ),
                    if (media.isNotEmpty && type.startsWith('audio/'))
                      AudioTile(api: api, media: media, type: type),
                    Text(
                      dateTimeLabel(item['created'], timeOnly: true),
                      style: const TextStyle(color: muted, fontSize: 8),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
