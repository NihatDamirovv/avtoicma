import 'dart:convert';

import 'package:carclubapp/api.dart';
import 'package:carclubapp/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets(
    'story opens private chat and club exposes admin and media controls',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);

      final sent = <Map<String, dynamic>>[];
      const club = <String, dynamic>{
        'id': 'c1',
        'name': 'Elantra Club AZ',
        'model': 'Hyundai Elantra',
        'city': 'Bakı',
        'members': 5,
        'role': 'admin',
      };
      final api = Community(
        live: false,
        client: MockClient((request) async {
          final path = request.url.path;
          if (request.method == 'POST' && path == '/dm/member') {
            sent.add(
              jsonDecode(utf8.decode(request.bodyBytes))
                  as Map<String, dynamic>,
            );
          }
          final result = switch (path) {
            '/clubs' => [club],
            '/clubs/c1/meetings' => [
              {
                'id': 'm1',
                'title': 'Bulvar görüşü',
                'venue': 'Bulvar',
                'scheduled': DateTime.now()
                    .add(const Duration(days: 2))
                    .millisecondsSinceEpoch,
                'lat': 40.37,
                'lng': 49.85,
              },
            ],
            '/stories' => [
              {
                'id': 's1',
                'author': 'member',
                'authorName': 'Rəşad',
                'area': 'Ağ Şəhər',
                'caption': 'Axşam',
                'media': 'mock',
                'type': 'image/jpeg',
              },
            ],
            '/dm/member' when request.method == 'POST' => {'id': 3},
            _ => <Object>[],
          };
          return http.Response.bytes(utf8.encode(jsonEncode(result)), 200);
        }),
      );
      api.ready = true;
      api.endpoint = Uri.parse('http://127.0.0.1:8787');
      api.me = {'id': 'admin', 'name': 'Elvin Əliyev'};
      await tester.pumpWidget(AvtoIcma(api: api));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ağ Şəhər'));
      await tester.pumpAndSettle();
      expect(find.text('Şəxsi mesaj yaz'), findsOneWidget);
      await tester.tap(find.text('Şəxsi mesaj yaz'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Mən də buradayam.');
      await tester.pump();
      await tester.tap(find.byTooltip('Göndər'));
      await tester.pumpAndSettle();
      expect(sent, [
        {'body': 'Mən də buradayam.', 'story': 's1'},
      ]);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Klublar').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Elantra Club AZ'));
      await tester.pumpAndSettle();
      expect(find.text('Bulvar görüşü'), findsOneWidget);
      expect(find.text('Görüş yarat'), findsOneWidget);
      await tester.tap(find.byTooltip('Foto, video və konum'));
      await tester.pumpAndSettle();
      expect(find.text('Maksimum 20 MB'), findsNothing);
      expect(find.text('Qalereyadan video'), findsOneWidget);
      expect(find.textContaining('1 MB'), findsNothing);
      expect(find.text('Qalereyadan foto'), findsOneWidget);
      expect(find.text('Cari konumu göndər'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Görüş yarat'));
      await tester.pumpAndSettle();
      expect(
        find.text('Bildiriş yalnız bu klubun üzvlərinə gedir.'),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      api.dispose();
    },
  );
}
