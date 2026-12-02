import 'dart:async';

import 'package:flutter/material.dart';

import 'api.dart';
import 'chat.dart';
import 'common.dart';
import 'media.dart';
import 'social.dart';
import 'ui.dart';

void openClub(BuildContext context, Community api, Json club) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ClubRoom(api: api, club: club),
      ),
    );

class ClubsScreen extends StatefulWidget {
  const ClubsScreen({super.key, required this.api});
  final Community api;
  @override
  State<ClubsScreen> createState() => _ClubsScreenState();
}

class _ClubsScreenState extends State<ClubsScreen> {
  Community get api => widget.api;
  String query = '';
  bool joined = false;
  late Future<List<Json>> clubs = load();

  Future<List<Json>> load() => api.list('/clubs', query: {'q': query});
  void reload() => setState(() {
    clubs = load();
  });
  Future<void> create() async {
    Json? created;
    final ok = await entryDialog(
      context,
      title: 'Klub yarat',
      fields: [
        line('name', 'Klubun adı'),
        line('model', 'Marka və model'),
        line('city', 'Şəhər'),
        line('description', 'Klub haqqında', lines: 3),
      ],
      action: 'Yarat',
      save: (body) async {
        created = await api.object('POST', '/clubs', data: body);
      },
    );
    if (ok == true && mounted && created != null) {
      reload();
      openClub(context, api, created!);
    }
  }

  Future<void> enter(Json club) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ClubRoom(api: api, club: club),
      ),
    );
    if (mounted) reload();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionTitle(
              'Klublar',
              action: AppButton('Klub yarat', icon: Icons.add, onTap: create),
            ),
            const SizedBox(height: 9),
            InputBox(
              'Klub, avtomobil modeli və ya şəhər',
              onSubmitted: (value) {
                query = value;
                reload();
              },
            ),
            const SizedBox(height: 8),
            Filters(
              const ['Hamısı', 'Klublarım'],
              selected: joined ? 1 : 0,
              onSelect: (value) => setState(() => joined = value == 1),
            ),
          ],
        ),
      ),
      Expanded(
        child: AsyncPane(
          future: clubs,
          retry: reload,
          buildData: (data) {
            final items = joined
                ? data.where((club) => club['role'] != null).toList()
                : data;
            return RefreshIndicator(
              onRefresh: () async {
                reload();
                try {
                  await clubs;
                } catch (_) {}
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: inset,
                children: [
                  if (items.isEmpty)
                    const Empty(
                      'Klub tapılmadı. Öz klubunu yarada bilərsən.',
                      icon: Icons.groups_2_outlined,
                    ),
                  for (final club in items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: InkWell(
                        onTap: () => enter(club),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          decoration: cardStyle(radius: 14),
                          padding: const EdgeInsets.all(11),
                          child: Row(
                            children: [
                              Avatar(
                                initials(j(club, 'name')),
                                strong: true,
                                size: 42,
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      j(club, 'name'),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      [
                                        j(club, 'model'),
                                        j(club, 'city'),
                                        '${j(club, 'members')} üzv',
                                      ].where((s) => s.isNotEmpty).join(' · '),
                                      style: const TextStyle(
                                        fontSize: 10,
                                        color: muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (club['role'] == 'admin')
                                const SmallLabel('Admin', background: lime)
                              else
                                const Icon(
                                  Icons.chevron_right,
                                  color: muted,
                                  size: 21,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    ],
  );
}

class ClubRoom extends StatefulWidget {
  const ClubRoom({super.key, required this.api, required this.club});
  final Community api;
  final Json club;
  @override
  State<ClubRoom> createState() => _ClubRoomState();
}

class _ClubRoomState extends State<ClubRoom> {
  Community get api => widget.api;
  late Json club = {...widget.club};
  String get path => '/clubs/${keyOf(club)}';
  bool get joined => club['role'] != null;
  bool get admin => club['role'] == 'admin';
  int tab = 0;
  bool changing = false;
  late Future<List<Json>> meetings = loadMeetings();
  late Future<List<Json>> posts = loadPosts();
  late Future<List<Json>> members = api.list('$path/members');
  Future<List<Json>> loadMeetings() => api.list('$path/meetings');
  Future<List<Json>> loadPosts() =>
      api.list('/posts', query: {'club': keyOf(club)});
  void reloadMeetings() => setState(() {
    meetings = loadMeetings();
  });
  void reloadPosts() => setState(() {
    posts = loadPosts();
  });

  Future<void> membership() async {
    if (changing) return;
    setState(() => changing = true);
    await attempt(context, () async {
      if (joined) {
        if (await ask(
              context,
              'Klubdan çıx',
              'Bu klubun söhbəti və görüş bildirişləri bağlanacaq.',
            ) !=
            true) {
          return;
        }
        await api.object('DELETE', '$path/join');
      } else {
        await api.object('POST', '$path/join');
      }
      final updated = (await api.list(
        '/clubs',
        query: {'q': j(club, 'name')},
      )).where((value) => keyOf(value) == keyOf(club)).firstOrNull;
      if (mounted) {
        setState(() {
          club = updated ?? {...club, 'role': joined ? null : 'member'};
          tab = 0;
        });
      }
    });
    if (mounted) setState(() => changing = false);
  }

  Future<void> createMeeting() async {
    final made = await showDialog<bool>(
      context: context,
      builder: (_) => MeetingDialog(api: api, path: path),
    );
    if (mounted && made == true) reloadMeetings();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(j(club, 'name')),
      actions: [
        if (joined && !admin)
          IconButton(
            onPressed: changing ? null : membership,
            tooltip: 'Klubdan çıx',
            icon: const Icon(Icons.logout_outlined),
          ),
      ],
    ),
    body: SafeArea(
      top: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 6),
            child: Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: forest,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Avatar(initials(j(club, 'name')), photo: true, size: 39),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          j(club, 'model'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          [
                            j(club, 'city'),
                            '${j(club, 'members')} üzv',
                          ].where((value) => value.isNotEmpty).join(' · '),
                          style: const TextStyle(
                            color: Color(0xffd4e4db),
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (admin) const SmallLabel('Admin', background: lime),
                ],
              ),
            ),
          ),
          if (joined)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 20, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Filters(
                  const ['Söhbət', 'Görüşlər', 'Paylaşımlar', 'Üzvlər'],
                  selected: tab,
                  onSelect: (value) => setState(() {
                    tab = value;
                    if (value == 1) meetings = loadMeetings();
                    if (value == 2) posts = loadPosts();
                    if (value == 3) members = api.list('$path/members');
                  }),
                ),
              ),
            ),
          Expanded(
            child: !joined
                ? ListView(
                    padding: inset,
                    children: [
                      if (j(club, 'description').isNotEmpty)
                        Text(j(club, 'description')),
                      const Empty(
                        'Söhbətə, görüşlərə və klub xəbərlərinə qoşulmaq üçün üzv ol.',
                        icon: Icons.groups_2_outlined,
                      ),
                      AppButton('Kluba qoşul', onTap: membership),
                    ],
                  )
                : switch (tab) {
                    0 => Conversation(
                      api: api,
                      path: '$path/messages',
                      header: AsyncPane(
                        future: meetings,
                        retry: reloadMeetings,
                        buildData: (entries) {
                          final upcoming = entries
                              .where(
                                (entry) =>
                                    (entry['scheduled'] as int) >
                                    DateTime.now().millisecondsSinceEpoch,
                              )
                              .firstOrNull;
                          return upcoming == null
                              ? (admin
                                    ? Align(
                                        alignment: Alignment.centerLeft,
                                        child: AppButton(
                                          'Görüş yarat',
                                          icon: Icons.event_available_outlined,
                                          onTap: createMeeting,
                                        ),
                                      )
                                    : const SizedBox.shrink())
                              : MeetingCard(
                                  meeting: upcoming,
                                  onNew: admin ? createMeeting : null,
                                );
                        },
                      ),
                    ),
                    1 => AsyncPane(
                      future: meetings,
                      retry: reloadMeetings,
                      buildData: (entries) => ListView(
                        padding: inset,
                        children: [
                          if (admin)
                            Align(
                              alignment: Alignment.centerRight,
                              child: AppButton(
                                'Görüş yarat',
                                icon: Icons.add,
                                onTap: createMeeting,
                              ),
                            ),
                          if (entries.isEmpty)
                            const Empty(
                              'Klub görüşü hələ elan edilməyib.',
                              icon: Icons.event_outlined,
                            ),
                          for (final meeting in entries)
                            MeetingCard(meeting: meeting),
                        ],
                      ),
                    ),
                    2 => AsyncPane(
                      future: posts,
                      retry: reloadPosts,
                      buildData: (data) => ListView(
                        padding: inset,
                        children: [
                          Align(
                            alignment: Alignment.centerRight,
                            child: AppButton(
                              'Paylaş',
                              icon: Icons.add,
                              onTap: () async {
                                if (await createPost(
                                          context,
                                          api,
                                          club: keyOf(club),
                                        ) ==
                                        true &&
                                    mounted) {
                                  reloadPosts();
                                }
                              },
                            ),
                          ),
                          if (data.isEmpty)
                            const Empty('Klubda paylaşım yoxdur.'),
                          for (final item in data)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: PostCard(
                                api: api,
                                post: item,
                                onChange: reloadPosts,
                                onOpen: () =>
                                    showPost(context, api, item, reloadPosts),
                              ),
                            ),
                        ],
                      ),
                    ),
                    _ => AsyncPane(
                      future: members,
                      retry: () => setState(() {
                        members = api.list('$path/members');
                      }),
                      buildData: (data) => ListView(
                        padding: inset,
                        children: [
                          for (final person in data)
                            ListTile(
                              leading: AccountAvatar(api: api, person: person),
                              title: Text(j(person, 'name')),
                              subtitle: Text(j(person, 'car')),
                              trailing: person['role'] == 'admin'
                                  ? const SmallLabel('Admin', background: lime)
                                  : null,
                              onTap: () =>
                                  showPerson(context, api, keyOf(person)),
                            ),
                        ],
                      ),
                    ),
                  },
          ),
        ],
      ),
    ),
  );
}

class MeetingCard extends StatelessWidget {
  const MeetingCard({super.key, required this.meeting, this.onNew});
  final Json meeting;
  final VoidCallback? onNew;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    decoration: cardStyle(color: const Color(0xffedf2e7), radius: 14),
    padding: const EdgeInsets.fromLTRB(11, 8, 11, 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.event_available_outlined, color: forest, size: 18),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                j(meeting, 'title'),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SmallLabel('Yalnız üzvlər', background: Colors.white),
          ],
        ),
        Text(
          '${dateTimeLabel(meeting['scheduled'])}  ·  ${j(meeting, 'venue')}',
          style: const TextStyle(fontSize: 10, color: muted),
        ),
        Wrap(
          spacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton.icon(
              onPressed: () => openPoint(
                context,
                meeting['lat'] as num,
                meeting['lng'] as num,
              ),
              icon: const Icon(Icons.location_on_outlined, size: 15),
              label: const Text('Xəritəyə bax'),
            ),
            if (onNew != null) AppButton('Görüş yarat', onTap: onNew!),
          ],
        ),
      ],
    ),
  );
}

class MeetingDialog extends StatefulWidget {
  const MeetingDialog({super.key, required this.api, required this.path});
  final Community api;
  final String path;
  @override
  State<MeetingDialog> createState() => _MeetingDialogState();
}

class _MeetingDialogState extends State<MeetingDialog> {
  final title = TextEditingController(),
      venue = TextEditingController(),
      coordinates = TextEditingController();
  DateTime? time;
  String? error;
  bool busy = false;
  @override
  void dispose() {
    title.dispose();
    venue.dispose();
    coordinates.dispose();
    super.dispose();
  }

  Future<void> schedule() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      initialDate: time ?? now,
    );
    if (date == null || !mounted) return;
    final hours = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(time ?? now),
    );
    if (hours != null && mounted) {
      setState(
        () => time = DateTime(
          date.year,
          date.month,
          date.day,
          hours.hour,
          hours.minute,
        ),
      );
    }
  }

  Future<void> locate() async {
    setState(() => busy = true);
    await attempt(context, () async {
      final point = await currentPoint();
      if (mounted) coordinates.text = '${j(point, 'lat')}, ${j(point, 'lng')}';
    });
    if (mounted) setState(() => busy = false);
  }

  Future<void> submit() async {
    final values = coordinates.text
        .split(',')
        .map((value) => double.tryParse(value.trim()))
        .toList();
    if (time == null ||
        values.length != 2 ||
        values.any((value) => value == null || !value.isFinite)) {
      setState(
        () => error =
            'Tarix, saat və konum seç. Koordinatı enlik, uzunluq kimi yaz.',
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.api.object(
        'POST',
        '${widget.path}/meetings',
        data: {
          'title': title.text,
          'venue': venue.text,
          'scheduled': time!.millisecondsSinceEpoch,
          'location': {'lat': values[0], 'lng': values[1]},
        },
      );
      if (mounted) Navigator.pop(context, true);
    } catch (exception) {
      if (mounted) setState(() => error = failureText(exception));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ComposerPanel(
    title: 'Görüş yarat',
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InputBox(
            'Görüşün adı',
            icon: Icons.event_outlined,
            controller: title,
          ),
          const SizedBox(height: 7),
          InputBox(
            'Məkanın adı',
            icon: Icons.place_outlined,
            controller: venue,
          ),
          TextButton.icon(
            onPressed: busy ? null : schedule,
            icon: const Icon(Icons.schedule),
            label: Text(
              time == null
                  ? 'Tarix və saat seç'
                  : dateTimeLabel(time!.millisecondsSinceEpoch),
            ),
          ),
          InputBox(
            '40.3700, 49.8500',
            icon: Icons.map_outlined,
            controller: coordinates,
          ),
          TextButton.icon(
            onPressed: busy ? null : locate,
            icon: const Icon(Icons.my_location),
            label: const Text('Cari konumu götür'),
          ),
          const Text(
            'Bildiriş yalnız bu klubun üzvlərinə gedir.',
            style: TextStyle(fontSize: 10, color: muted),
          ),
          if (error != null)
            Text(error!, style: const TextStyle(fontSize: 11, color: burnt)),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: const Text('Ləğv et'),
      ),
      if (busy)
        const CircularProgressIndicator()
      else
        AppButton('Görüşü elan et', onTap: submit),
    ],
  );
}

class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key, required this.api});
  final Community api;
  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  late Future<List<Json>> rows = load();
  Future<List<Json>> load() async {
    final list = await widget.api.list('/notifications');
    await widget.api.object('POST', '/notifications/read');
    return list;
  }

  void reload() => setState(() {
    rows = load();
  });
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Bildirişlər'),
      actions: [
        IconButton(
          icon: const Icon(Icons.notifications_active_outlined),
          tooltip: 'Telefon bildirişləri',
          onPressed: () => attempt(context, () async {
            await widget.api.enablePush(request: true);
            if (context.mounted && widget.api.firebaseReady) {
              notice(context, 'Telefon bildirişləri aktivdir.');
            }
          }),
        ),
      ],
    ),
    body: AsyncPane(
      future: rows,
      retry: reload,
      buildData: (data) => RefreshIndicator(
        onRefresh: () async {
          reload();
          try {
            await rows;
          } catch (_) {}
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: inset,
          children: [
            if (data.isEmpty)
              const Empty(
                'Hələ bildiriş yoxdur.',
                icon: Icons.notifications_outlined,
              ),
            for (final item in data)
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: pale,
                  child: Icon(Icons.event_outlined, color: forest),
                ),
                title: Text(j(item, 'title')),
                subtitle: Text(j(item, 'body')),
                onTap: () => attempt(context, () async {
                  final clubs = await widget.api.list(
                    '/clubs',
                    query: {'q': j(item, 'title')},
                  );
                  final club = clubs
                      .where((club) => keyOf(club) == j(item, 'club'))
                      .firstOrNull;
                  if (club != null && context.mounted) {
                    openClub(context, widget.api, club);
                  }
                }),
              ),
          ],
        ),
      ),
    ),
  );
}
