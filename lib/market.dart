import 'package:flutter/material.dart';

import 'api.dart';
import 'chat.dart';
import 'common.dart';
import 'media.dart';
import 'social.dart';
import 'ui.dart';

class DirectoryScreen extends StatefulWidget {
  const DirectoryScreen({super.key, required this.api, required this.parts});
  final Community api;
  final bool parts;
  @override
  State<DirectoryScreen> createState() => _DirectoryScreenState();
}

class _DirectoryScreenState extends State<DirectoryScreen> {
  Community get api => widget.api;
  bool get parts => widget.parts;
  List<String> get labels => parts
      ? const [
          'Hamısı',
          'İşıq sistemi',
          'Mühərrik',
          'Asqı',
          'Elektrik',
          'Kuzov',
          'Digər',
        ]
      : const [
          'Hamısı',
          'Diaqnostika',
          'Elektrik',
          'Mühərrik',
          'Asqı',
          'Kuzov',
          'Digər',
        ];
  int filter = 0;
  String search = '';
  late Future<List<Json>> rows = load();
  Future<List<Json>> load() => api.list(
    '/listings',
    query: {
      'kind': parts ? 'part' : 'mechanic',
      'q': search,
      if (filter != 0) 'category': labels[filter],
    },
  );
  void reload() => setState(() {
    rows = load();
  });
  Future<void> create() async {
    final saved = await entryDialog(
      context,
      title: parts ? 'Ehtiyat hissəsi elanı' : 'Usta xidməti elanı',
      fields: [
        line('title', parts ? 'Hissənin adı' : 'Ustanın və ya servisin adı'),
        line('model', parts ? 'Uyğun marka və model' : 'İşlədiyin markalar'),
        line('city', 'Şəhər və ya rayon'),
        if (parts)
          line(
            'price',
            'Qiymət (AZN)',
            keyboard: const TextInputType.numberWithOptions(decimal: true),
          ),
        line(
          'note',
          parts ? 'Vəziyyəti və detalları yaz' : 'Xidmətləri və iş vaxtını yaz',
          lines: 3,
        ),
      ],
      choices: labels.skip(1).toList(),
      attach: MediaTools(api).photo,
      action: 'Elan ver',
      save: (data) async {
        int? price;
        if (parts && j(data, 'price').isNotEmpty) {
          final amount = double.tryParse(j(data, 'price').replaceAll(',', '.'));
          if (amount == null || !amount.isFinite || amount < 0) {
            throw const ApiError('Qiyməti düzgün yaz.');
          }
          price = (amount * 100).round();
        }
        await api.object(
          'POST',
          '/listings',
          data: {
            ...data,
            'kind': parts ? 'part' : 'mechanic',
            'category': data['choice'],
            'price': price,
          },
        );
      },
    );
    if (saved == true && mounted) reload();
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
              parts ? 'Ehtiyat hissələri' : 'Ustalar',
              action: AppButton('Elan ver', icon: Icons.add, onTap: create),
            ),
            const SizedBox(height: 10),
            InputBox(
              parts
                  ? 'Hissə adı, model və ya şəhər'
                  : 'Usta, xidmət və ya rayon',
              onSubmitted: (value) {
                search = value;
                reload();
              },
            ),
            const SizedBox(height: 8),
            Filters(
              labels,
              selected: filter,
              onSelect: (value) {
                filter = value;
                reload();
              },
            ),
          ],
        ),
      ),
      Expanded(
        child: AsyncPane(
          future: rows,
          retry: reload,
          buildData: (items) => RefreshIndicator(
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
                const SizedBox(height: 3),
                Text(
                  parts ? 'Son elanlar' : 'Xidmətlər',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 7),
                if (items.isEmpty)
                  Empty(
                    parts
                        ? 'Uyğun ehtiyat hissəsi elanı tapılmadı.'
                        : 'Uyğun usta elanı tapılmadı.',
                    icon: parts
                        ? Icons.handyman_outlined
                        : Icons.build_circle_outlined,
                  ),
                for (final item in items)
                  ListingCard(
                    api: api,
                    item: item,
                    parts: parts,
                    onChange: reload,
                  ),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}

class ListingCard extends StatelessWidget {
  const ListingCard({
    super.key,
    required this.api,
    required this.item,
    required this.parts,
    required this.onChange,
  });
  final Community api;
  final Json item;
  final bool parts;
  final VoidCallback onChange;

  String price() {
    final value = item['price'];
    if (value is! num) return 'Razılaşma';
    return '${(value / 100).toStringAsFixed(value % 100 == 0 ? 0 : 2).replaceAll('.', ',')} AZN';
  }

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 9),
    decoration: cardStyle(),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (item['media'] != null)
          GestureDetector(
            onTap: () =>
                openMedia(context, api, j(item, 'media'), 'image/jpeg'),
            child: ProtectedPhoto(api: api, id: j(item, 'media'), height: 152),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 9, 12, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (!parts) ...[
                    const CircleAvatar(
                      backgroundColor: pale,
                      child: Icon(Icons.build_outlined, color: forest),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      j(item, 'title'),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (parts)
                    Text(
                      price(),
                      style: const TextStyle(
                        color: forest,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                [
                  j(item, 'model'),
                  j(item, 'city'),
                ].where((value) => value.isNotEmpty).join(' · '),
                style: const TextStyle(color: muted, fontSize: 10),
              ),
              Text(
                j(item, 'note'),
                style: const TextStyle(fontSize: 11, height: 1.48),
              ),
              Wrap(
                spacing: 7,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SmallLabel(j(item, 'category')),
                  TextButton(
                    onPressed: () =>
                        showPerson(context, api, j(item, 'author')),
                    child: Text(j(item, 'authorName')),
                  ),
                  if (item['author'] != api.self)
                    AppButton(
                      parts ? 'Satıcıya yaz' : 'Ustaya yaz',
                      onTap: () => openDirect(context, api, {
                        'id': item['author'],
                        'name': item['authorName'],
                      }),
                    ),
                  PopupMenuButton<String>(
                    onSelected: (value) async {
                      if (value == 'report') {
                        await reportDialog(context, api, 'listing', item['id']);
                        return;
                      }
                      if (await ask(
                                context,
                                'Elanı sil',
                                'Elan siyahıdan silinsin?',
                              ) ==
                              true &&
                          context.mounted) {
                        await attempt(context, () async {
                          await api.object(
                            'DELETE',
                            '/listings/${keyOf(item)}',
                          );
                          onChange();
                        });
                      }
                    },
                    itemBuilder: (_) => [
                      item['author'] == api.self
                          ? const PopupMenuItem(
                              value: 'delete',
                              child: Text('Elanı sil'),
                            )
                          : const PopupMenuItem(
                              value: 'report',
                              child: Text('Şikayət et'),
                            ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
