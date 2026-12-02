import 'package:flutter/material.dart';

import 'api.dart';
import 'chat.dart';
import 'clubs.dart';
import 'common.dart';
import 'media.dart';
import 'ui.dart';

class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key, required this.api, required this.onClubs});
  final Community api;
  final VoidCallback onClubs;
  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  Community get api => widget.api;
  int filter = 0;
  late Future<({List<Json> posts, List<Json> clubs, List<Json> stories})> data =
      load();
  Future<({List<Json> posts, List<Json> clubs, List<Json> stories})>
  load() async {
    final all = await Future.wait([
      api.list(
        '/posts',
        query: filter == 0 ? null : {'kind': filter == 1 ? 'issue' : 'club'},
      ),
      api.list('/clubs'),
      api.list('/stories'),
    ]);
    return (posts: all[0], clubs: all[1], stories: all[2]);
  }

  Future<void> refresh() async {
    setState(() {
      data = load();
    });
    try {
      await data;
    } catch (_) {}
  }

  Future<void> post() async {
    final result = await createPost(context, api);
    if (result == true && mounted) refresh();
  }

  Future<void> addStory() async {
    if (await createStory(context, api) == true && mounted) refresh();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
        child: SectionTitle(
          'İcma lenti',
          action: AppButton('Paylaş', icon: Icons.add, onTap: post),
        ),
      ),
      Expanded(
        child: AsyncPane(
          future: data,
          retry: refresh,
          buildData: (snapshot) {
            final club = snapshot.clubs
                .where((item) => item['role'] != null)
                .firstOrNull;
            return RefreshIndicator(
              onRefresh: refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: inset,
                children: [
                  SizedBox(
                    height: 79,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        StoryCircle(
                          label: 'Əlavə et',
                          onTap: addStory,
                          face: const CircleAvatar(
                            radius: 22,
                            backgroundColor: pale,
                            child: Icon(Icons.add, color: forest),
                          ),
                        ),
                        for (final story in snapshot.stories.take(8))
                          StoryCircle(
                            label: j(story, 'area').isEmpty
                                ? j(story, 'authorName')
                                : j(story, 'area'),
                            onTap: () =>
                                showStory(context, api, story, refresh),
                            face: AccountAvatar(
                              api: api,
                              person: story,
                              size: 44,
                            ),
                          ),
                        StoryCircle(
                          label: 'Hekayələr',
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => StoryGallery(api: api),
                            ),
                          ),
                          face: const CircleAvatar(
                            radius: 22,
                            backgroundColor: lime,
                            child: Icon(
                              Icons.auto_awesome_motion_outlined,
                              color: forest,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Filters(
                    const ['Hamısı', 'Nasazlıqlar', 'Klub xəbərləri'],
                    selected: filter,
                    onSelect: (value) {
                      setState(() => filter = value);
                      refresh();
                    },
                  ),
                  const SizedBox(height: 13),
                  if (filter != 1) ...[
                    ClubBanner(
                      club: club,
                      onTap: club == null
                          ? widget.onClubs
                          : () => openClub(context, api, club),
                    ),
                    const SizedBox(height: 14),
                  ],
                  const Row(
                    children: [
                      Text(
                        'Son paylaşımlar',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Spacer(),
                      Icon(Icons.swap_vert_rounded, size: 16, color: muted),
                      SizedBox(width: 4),
                      Text(
                        'Ən yeni',
                        style: TextStyle(fontSize: 10, color: muted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (snapshot.posts.isEmpty)
                    const Empty(
                      'Hələ paylaşım yoxdur. İlk sualı və ya xəbəri sən paylaş.',
                    ),
                  for (final post in snapshot.posts)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 9),
                      child: PostCard(
                        api: api,
                        post: post,
                        onOpen: () => showPost(context, api, post, refresh),
                        onChange: refresh,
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

class StoryCircle extends StatelessWidget {
  const StoryCircle({
    super.key,
    required this.label,
    required this.face,
    required this.onTap,
  });
  final String label;
  final Widget face;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 72,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(13),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: forest, width: 1.3),
            ),
            child: face,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w600,
              color: muted,
            ),
          ),
        ],
      ),
    ),
  );
}

class ClubBanner extends StatelessWidget {
  const ClubBanner({super.key, required this.club, required this.onTap});
  final Json? club;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(18),
    child: SizedBox(
      height: 190,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            car,
            fit: BoxFit.cover,
            alignment: const Alignment(0, .17),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x2513211c),
                  Color(0x0513211c),
                  Color(0xf0142820),
                ],
                stops: [0, .35, 1],
              ),
            ),
          ),
          Positioned(
            top: 12,
            left: 12,
            child: SmallLabel(
              club == null ? 'Klublar' : 'Sənin klubun',
              background: lime,
              icon: Icons.groups_outlined,
            ),
          ),
          Positioned(
            left: 14,
            right: 12,
            bottom: 11,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        club == null ? 'Klubunu tap' : j(club!, 'name'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          height: 1.15,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.7,
                        ),
                      ),
                      Text(
                        club == null
                            ? 'Modelinə uyğun icmaya qoşul'
                            : '${j(club!, 'members')} üzv  ·  ${j(club!, 'city')}',
                        style: const TextStyle(
                          color: Color(0xffe2ede5),
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
                AppButton(
                  club == null ? 'Klublara bax' : 'Kluba bax',
                  onTap: onTap,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

Future<bool?> createPost(BuildContext context, Community api, {String? club}) =>
    entryDialog(
      context,
      title: 'Yeni paylaşım',
      fields: [line('title', 'Başlıq'), line('body', 'Ətraflı yaz', lines: 4)],
      choices: club == null ? const ['Nasazlıq', 'Ümumi paylaşım'] : const [],
      attach: MediaTools(api).photo,
      action: 'Paylaş',
      save: (body) async {
        await api.object(
          'POST',
          '/posts',
          data: {
            ...body,
            'club': club,
            'kind': club != null
                ? 'club'
                : body['choice'] == 'Nasazlıq'
                ? 'issue'
                : 'general',
          },
        );
      },
    );

class PostCard extends StatelessWidget {
  const PostCard({
    super.key,
    required this.api,
    required this.post,
    required this.onChange,
    this.onOpen,
    this.full = false,
  });
  final Community api;
  final Json post;
  final VoidCallback onChange;
  final VoidCallback? onOpen;
  final bool full;
  @override
  Widget build(BuildContext context) {
    final issue = post['kind'] == 'issue';
    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: cardStyle(),
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                InkWell(
                  onTap: () => showPerson(context, api, j(post, 'author')),
                  borderRadius: BorderRadius.circular(40),
                  child: AccountAvatar(api: api, person: post, size: 35),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        j(post, 'authorName'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        [
                          j(post, 'car'),
                          dateTimeLabel(post['created']),
                        ].where((s) => s.isNotEmpty).join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 9, color: muted),
                      ),
                    ],
                  ),
                ),
                SmallLabel(
                  issue
                      ? 'Nasazlıq'
                      : post['kind'] == 'club'
                      ? 'Klub'
                      : 'Paylaşım',
                  color: issue ? burnt : forest,
                  background: issue ? peach : pale,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              j(post, 'title'),
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 16,
                letterSpacing: -.35,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              j(post, 'body'),
              maxLines: full ? null : 3,
              overflow: full ? null : TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: muted, height: 1.52),
            ),
            if (post['media'] != null) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: GestureDetector(
                  onTap: () =>
                      openMedia(context, api, j(post, 'media'), 'image/jpeg'),
                  child: ProtectedPhoto(
                    api: api,
                    id: j(post, 'media'),
                    height: full ? 200 : 145,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            const Divider(height: 1, color: stroke),
            Row(
              children: [
                TextButton.icon(
                  onPressed: onOpen,
                  icon: const Icon(Icons.chat_bubble_outline, size: 15),
                  label: Text('${j(post, 'replies')} şərh'),
                ),
                TextButton.icon(
                  onPressed: () => attempt(context, () async {
                    await api.object('POST', '/posts/${keyOf(post)}/like');
                    onChange();
                  }),
                  icon: Icon(
                    post['liked'] == 1 ? Icons.favorite : Icons.favorite_border,
                    size: 17,
                  ),
                  label: Text(j(post, 'likes')),
                ),
                const Spacer(),
                PopupMenuButton<String>(
                  onSelected: (value) async {
                    if (value == 'report') {
                      await reportDialog(context, api, 'post', post['id']);
                      return;
                    }
                    if (await ask(
                              context,
                              'Paylaşımı sil',
                              'Paylaşım və şərhləri silinsin?',
                            ) ==
                            true &&
                        context.mounted) {
                      await attempt(context, () async {
                        await api.object('DELETE', '/posts/${keyOf(post)}');
                        if (full && context.mounted) Navigator.pop(context);
                        onChange();
                      });
                    }
                  },
                  itemBuilder: (_) => [
                    if (post['author'] == api.self)
                      const PopupMenuItem(value: 'delete', child: Text('Sil')),
                    if (post['author'] != api.self)
                      const PopupMenuItem(
                        value: 'report',
                        child: Text('Şikayət et'),
                      ),
                  ],
                  icon: const Icon(Icons.more_horiz, size: 20),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showPost(
  BuildContext context,
  Community api,
  Json post,
  VoidCallback onChange,
) async {
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PostScreen(api: api, id: keyOf(post)),
    ),
  );
  if (context.mounted) onChange();
}

class PostScreen extends StatefulWidget {
  const PostScreen({super.key, required this.api, required this.id});
  final Community api;
  final String id;
  @override
  State<PostScreen> createState() => _PostScreenState();
}

class _PostScreenState extends State<PostScreen> {
  Community get api => widget.api;
  String get route => '/posts/${widget.id}';
  final comment = TextEditingController();
  bool busy = false;
  late Future<(Json, List<Json>)> data = load();
  Future<(Json, List<Json>)> load() async {
    final values = await Future.wait([
      api.object('GET', route),
      api.list('$route/comments'),
    ]);
    return (values[0] as Json, values[1] as List<Json>);
  }

  void reload() => setState(() {
    data = load();
  });
  @override
  void dispose() {
    comment.dispose();
    super.dispose();
  }

  Future<void> send(String ignored) async {
    if (busy || comment.text.trim().isEmpty) return;
    setState(() => busy = true);
    await attempt(context, () async {
      await api.object('POST', '$route/comments', data: {'body': comment.text});
      if (mounted) {
        comment.clear();
        reload();
      }
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Paylaşım')),
    body: Column(
      children: [
        Expanded(
          child: AsyncPane(
            future: data,
            retry: reload,
            buildData: (value) => ListView(
              padding: inset,
              children: [
                PostCard(
                  api: api,
                  post: value.$1,
                  full: true,
                  onChange: reload,
                ),
                const SizedBox(height: 12),
                SectionTitle('Şərhlər (${value.$2.length})'),
                const SizedBox(height: 8),
                if (value.$2.isEmpty) const Empty('Hələ şərh yoxdur.'),
                for (final item in value.$2)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Container(
                      decoration: cardStyle(radius: 12),
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AccountAvatar(api: api, person: item, size: 32),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  j(item, 'authorName'),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  j(item, 'body'),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: muted,
                                    height: 1.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 5, 20, 10),
            child: Row(
              children: [
                Expanded(
                  child: InputBox(
                    'Şərh yaz…',
                    icon: Icons.chat_bubble_outline,
                    controller: comment,
                    onSubmitted: send,
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filled(
                  onPressed: busy ? null : () => send(comment.text),
                  icon: const Icon(Icons.send_rounded, size: 19),
                  tooltip: 'Göndər',
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

Future<bool?> createStory(BuildContext context, Community api) async {
  final picked = await attachmentMenu(context, story: true);
  if (picked == null || !context.mounted) return false;
  String? media;
  final tools = MediaTools(api);
  await attempt(context, () async {
    media = picked == Attachment.photo || picked == Attachment.camera
        ? await tools.photo(source: sourceFor(picked))
        : (await tools.video(source: sourceFor(picked)))?.id;
  });
  if (media == null || !context.mounted) return false;
  return entryDialog(
    context,
    title: 'Hekayə paylaş',
    fields: [
      line('caption', 'Mətn (istəyə görə)', lines: 2),
      line('area', 'Məkan adı (istəyə görə)'),
    ],
    action: 'Paylaş',
    save: (body) async {
      await api.object('POST', '/stories', data: {...body, 'media': media});
    },
  );
}

void showStory(
  BuildContext context,
  Community api,
  Json story,
  VoidCallback onExit,
) async {
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => StoryScreen(api: api, story: story),
    ),
  );
  if (context.mounted) onExit();
}

class StoryGallery extends StatefulWidget {
  const StoryGallery({super.key, required this.api});
  final Community api;
  @override
  State<StoryGallery> createState() => _StoryGalleryState();
}

class _StoryGalleryState extends State<StoryGallery> {
  late Future<List<Json>> items = widget.api.list('/stories');
  void reload() => setState(() {
    items = widget.api.list('/stories');
  });
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Hekayələr'),
      actions: [
        IconButton(
          icon: const Icon(Icons.add),
          tooltip: 'Hekayə yarat',
          onPressed: () async {
            if (await createStory(context, widget.api) == true && mounted) {
              reload();
            }
          },
        ),
      ],
    ),
    body: AsyncPane(
      future: items,
      retry: reload,
      buildData: (stories) => ListView(
        padding: inset,
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            margin: const EdgeInsets.only(bottom: 24),
            decoration: BoxDecoration(
              color: forest,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.auto_awesome_rounded, color: lime, size: 28),
                const SizedBox(height: 14),
                const Text(
                  'Yolun hekayəsini paylaş',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Bir an, bir məkan, yeni tanışlıqlar.',
                  style: TextStyle(color: Color(0xffc4d3c7), fontSize: 12),
                ),
                const SizedBox(height: 16),
                AppButton(
                  'Hekayə əlavə et',
                  icon: Icons.add,
                  onTap: () async {
                    if (await createStory(context, widget.api) == true &&
                        mounted) {
                      reload();
                    }
                  },
                ),
              ],
            ),
          ),
          const Text(
            'İcmadan anlar',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 14),
          if (stories.isEmpty)
            const Empty(
              'İlk hekayəni sən paylaş.',
              icon: Icons.auto_awesome_outlined,
            ),
          for (final story in stories)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Material(
                color: forest,
                borderRadius: BorderRadius.circular(24),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => showStory(context, widget.api, story, reload),
                  child: SizedBox(
                    height: 270,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (!j(story, 'type').startsWith('video/'))
                          ProtectedPhoto(
                            api: widget.api,
                            id: j(story, 'media'),
                            height: 270,
                          ),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.transparent, Color(0xe610231a)],
                            ),
                          ),
                        ),
                        if (j(story, 'type').startsWith('video/'))
                          const Center(
                            child: Icon(
                              Icons.play_circle_fill_rounded,
                              color: lime,
                              size: 58,
                            ),
                          ),
                        Positioned(
                          top: 16,
                          left: 16,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: lime,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Text(
                              '24 saat',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 18,
                          right: 18,
                          bottom: 20,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (j(story, 'area').isNotEmpty)
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.place_rounded,
                                      color: lime,
                                      size: 16,
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        j(story, 'area'),
                                        style: const TextStyle(
                                          color: lime,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  AccountAvatar(
                                    api: widget.api,
                                    person: story,
                                    size: 36,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      j(story, 'authorName'),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                  const Icon(
                                    Icons.arrow_forward_rounded,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                ],
                              ),
                              if (j(story, 'caption').isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 10),
                                  child: Text(
                                    j(story, 'caption'),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class StoryScreen extends StatelessWidget {
  const StoryScreen({super.key, required this.api, required this.story});
  final Community api;
  final Json story;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: forest,
    appBar: AppBar(
      backgroundColor: forest,
      foregroundColor: Colors.white,
      title: Text(
        j(story, 'authorName'),
        style: const TextStyle(color: Colors.white),
      ),
      actions: [
        IconButton(
          tooltip: story['author'] == api.self ? 'Hekayəni sil' : 'Şikayət et',
          icon: Icon(
            story['author'] == api.self
                ? Icons.delete_outline
                : Icons.flag_outlined,
          ),
          onPressed: () async {
            if (story['author'] != api.self) {
              await reportDialog(context, api, 'story', story['id']);
              return;
            }
            if (await ask(context, 'Hekayəni sil', 'Bu hekayə silinsin?') ==
                    true &&
                context.mounted) {
              await attempt(context, () async {
                await api.object('DELETE', '/stories/${keyOf(story)}');
                if (context.mounted) Navigator.pop(context);
              });
            }
          },
        ),
      ],
    ),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 13),
        child: Column(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(17),
                child: LayoutBuilder(
                  builder: (context, box) {
                    return j(story, 'type').startsWith('video/')
                        ? VideoView(api: api, media: j(story, 'media'))
                        : ProtectedPhoto(
                            api: api,
                            id: j(story, 'media'),
                            height: box.maxHeight,
                            fit: BoxFit.contain,
                          );
                  },
                ),
              ),
            ),
            const SizedBox(height: 8),
            if (j(story, 'area').isNotEmpty)
              SmallLabel(
                j(story, 'area'),
                background: lime,
                icon: Icons.place_outlined,
              ),
            if (j(story, 'caption').isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  j(story, 'caption'),
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            if (story['author'] != api.self)
              SizedBox(
                width: double.infinity,
                child: AppButton(
                  'Şəxsi mesaj yaz',
                  icon: Icons.send_outlined,
                  onTap: () => openDirect(context, api, {
                    'id': story['author'],
                    'name': story['authorName'],
                    'avatar': story['avatar'],
                  }, story: story),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.api, required this.onServer});
  final Community api;
  final VoidCallback onServer;
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Community get api => widget.api;
  late Future<List<Json>> posts = load();
  Future<List<Json>> load() => api.list('/posts', query: {'author': api.self});
  void reload() => setState(() {
    posts = load();
  });
  Future<void> edit() async {
    final user = api.me!;
    await entryDialog(
      context,
      title: 'Profili redaktə et',
      fields: [
        line('name', 'Profil adı'),
        line('car', 'Avtomobil'),
        line('city', 'Şəhər'),
        line('bio', 'Bio', lines: 3),
      ],
      initial: {
        for (final field in ['name', 'car', 'city', 'bio'])
          field: j(user, field),
      },
      attach: MediaTools(api).photo,
      save: (data) => api.updateMe({
        ...data,
        if (data['media'] != null) 'avatar': data['media'],
      }),
    );
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: inset,
    children: [
      SectionTitle(
        'Profilim',
        action: AppButton('Redaktə et', icon: Icons.edit_outlined, onTap: edit),
      ),
      const SizedBox(height: 10),
      ProfileCard(api: api, person: api.me!),
      const SizedBox(height: 12),
      const Text(
        'Paylaşımlarım',
        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
      AsyncPane(
        future: posts,
        retry: reload,
        buildData: (items) => Column(
          children: [
            if (items.isEmpty) const Empty('Hələ paylaşımın yoxdur.'),
            for (final post in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: PostCard(
                  api: api,
                  post: post,
                  onOpen: () => showPost(context, api, post, reload),
                  onChange: reload,
                ),
              ),
          ],
        ),
      ),
      TextButton.icon(
        onPressed: widget.onServer,
        icon: const Icon(Icons.dns_outlined, size: 17),
        label: const Text('Server bağlantısı'),
      ),
      TextButton.icon(
        onPressed: api.signOut,
        icon: const Icon(Icons.logout, size: 17),
        label: const Text('Hesabdan çıx'),
      ),
    ],
  );
}

class ProfileCard extends StatelessWidget {
  const ProfileCard({super.key, required this.api, required this.person});
  final Community api;
  final Json person;
  @override
  Widget build(BuildContext context) => Container(
    decoration: cardStyle(radius: 18),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            if (person['avatar'] != null)
              ProtectedPhoto(api: api, id: j(person, 'avatar'), height: 132)
            else
              Image.asset(
                car,
                height: 132,
                width: double.infinity,
                fit: BoxFit.cover,
              ),
            Positioned(
              left: 13,
              bottom: -21,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: AccountAvatar(api: api, person: person, size: 54),
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(15, 27, 15, 13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                j(person, 'name'),
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (j(person, 'city').isNotEmpty)
                Text(
                  j(person, 'city'),
                  style: const TextStyle(color: muted, fontSize: 11),
                ),
              if (j(person, 'bio').isNotEmpty)
                Text(
                  j(person, 'bio'),
                  style: const TextStyle(fontSize: 12, height: 1.45),
                ),
              if (j(person, 'car').isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child: SmallLabel(
                    j(person, 'car'),
                    icon: Icons.directions_car_filled_outlined,
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

void showPerson(BuildContext context, Community api, String id) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PersonScreen(api: api, id: id),
      ),
    );

class PersonScreen extends StatefulWidget {
  const PersonScreen({super.key, required this.api, required this.id});
  final Community api;
  final String id;
  @override
  State<PersonScreen> createState() => _PersonScreenState();
}

class _PersonScreenState extends State<PersonScreen> {
  Community get api => widget.api;
  late Future<Json> person = load();
  Future<Json> load() => api.object('GET', '/users/${widget.id}');
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Profil')),
    body: AsyncPane(
      future: person,
      retry: () => setState(() {
        person = load();
      }),
      buildData: (value) => ListView(
        padding: inset,
        children: [
          ProfileCard(api: api, person: value),
          if (widget.id != api.self) ...[
            const SizedBox(height: 7),
            AppButton(
              'Şəxsi mesaj yaz',
              icon: Icons.chat_bubble_outline,
              onTap: () => openDirect(context, api, value),
            ),
            TextButton(
              onPressed: () => reportDialog(context, api, 'user', widget.id),
              child: const Text('Şikayət et'),
            ),
            TextButton(
              onPressed: () async {
                if (await ask(
                          context,
                          'İstifadəçini blokla',
                          'Paylaşımları və şəxsi mesajları gizlədilsin?',
                        ) ==
                        true &&
                    context.mounted) {
                  await attempt(context, () async {
                    await api.object('POST', '/users/${widget.id}/block');
                    if (context.mounted) Navigator.pop(context);
                  });
                }
              },
              child: const Text('Blokla'),
            ),
          ],
        ],
      ),
    ),
  );
}
