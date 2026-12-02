import 'dart:convert';

import 'package:carclubapp/api.dart';
import 'package:carclubapp/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('cleartext is confined to a private network', () {
    expect(parseEndpoint('http://192.168.0.110:8787').port, 8787);
    expect(parseEndpoint('example.org').scheme, 'https');
    expect(() => parseEndpoint('http://example.org'), throwsA(isA<ApiError>()));
    expect(
      () => parseEndpoint('https://user@example.org'),
      throwsA(isA<ApiError>()),
    );
    expect(
      () => parseEndpoint('https://example.org?h=1'),
      throwsA(isA<ApiError>()),
    );
  });

  testWidgets('name-only registration opens the feed and directory', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final calls = <String>[];
    const person = <String, dynamic>{
      'id': 'tester',
      'name': 'Aysel Məmmədova',
      'city': 'Bakı',
      'car': 'Elantra',
    };
    final api = Community(
      live: false,
      client: MockClient((request) async {
        calls.add('${request.method} ${request.url.path}');
        final value = switch (request.url.path) {
          '/auth/register' => {'token': 'test-token', 'user': person},
          '/auth/logout' => <String, dynamic>{},
          '/notifications' || '/stories' || '/posts' || '/dm' => <Object>[],
          '/clubs' => [
            {
              'id': 'demo',
              'name': 'Elantra Club AZ',
              'model': 'Elantra',
              'city': 'Bakı',
              'role': 'admin',
              'members': 4,
            },
          ],
          '/listings' => [
            {
              'id': 1,
              'author': 'other',
              'authorName': 'Vüsal',
              'title': 'Elantra ön fara',
              'category': 'İşıq sistemi',
              'city': 'Bakı',
              'note': 'İşlənmiş',
              'price': 14500,
            },
          ],
          _ => <Object>[],
        };
        if (request.url.path == '/auth/register') {
          final json = jsonDecode(
            utf8.decode(request.bodyBytes),
          ) as Map<String, dynamic>;
          expect(json, {
            'firstName': 'Aysel',
            'lastName': 'Məmmədova',
            'password': 'example123',
          });
        }
        if (request.url.path == '/listings') {
          expect(request.headers['authorization'], 'Bearer test-token');
        }
        return http.Response.bytes(
          utf8.encode(jsonEncode(value)),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    api.ready = true;
    api.endpoint = Uri.parse('http://127.0.0.1:8787');
    await tester.pumpWidget(AvtoIcma(api: api));
    await tester.pumpAndSettle();
    expect(find.text('Xoş gəlmisən'), findsOneWidget);
    final signup = find.text('Hesabın yoxdur? Qeydiyyatdan keç');
    await tester.ensureVisible(signup);
    await tester.tap(signup);
    await tester.pumpAndSettle();
    expect(find.text('Hesab yarat'), findsOneWidget);
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Aysel');
    await tester.enterText(fields.at(1), 'Məmmədova');
    await tester.enterText(fields.at(2), 'example123');
    final submit = find.text('Qeydiyyatdan keç');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('İcma lenti'), findsOneWidget);
    expect(find.text('Elantra Club AZ'), findsOneWidget);
    await tester.tap(find.text('Hissələr'));
    await tester.pumpAndSettle();
    expect(find.text('Elantra ön fara'), findsOneWidget);
    expect(find.text('145 AZN'), findsOneWidget);
    expect(calls, contains('GET /listings'));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    api.dispose();
  });
}
