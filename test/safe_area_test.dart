import 'package:carclubapp/api.dart';
import 'package:carclubapp/main.dart';
import 'package:carclubapp/media.dart';
import 'package:carclubapp/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final sample in [
    (
      name: 'Android navigation buttons',
      size: const Size(390, 844),
      insets: const FakeViewPadding(top: 24, bottom: 48),
    ),
    (
      name: 'iPhone Dynamic Island',
      size: const Size(393, 852),
      insets: const FakeViewPadding(top: 59, bottom: 34),
    ),
    (
      name: 'iPhone landscape cutout',
      size: const Size(852, 393),
      insets: const FakeViewPadding(left: 59, right: 59, bottom: 21),
    ),
  ]) {
    testWidgets(
      '${sample.name}: routes, media and keyboard respect safe bounds',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = sample.size;
        t.view.padding = sample.insets;
        t.view.viewPadding = sample.insets;
        addTearDown(t.view.reset);
        final api = Community(live: false)..ready = true;
        await t.pumpWidget(AvtoIcma(api: api));
        await t.pumpAndSettle();
        final safe = Rect.fromLTRB(
          sample.insets.left,
          sample.insets.top,
          sample.size.width - sample.insets.right,
          sample.size.height - sample.insets.bottom,
        );
        expect(t.getRect(find.byType(Navigator)), safe);
        final context = t.element(find.byType(AuthScreen));
        attachmentMenu(context);
        await t.pumpAndSettle();
        final sheet = t.getRect(find.byType(BottomSheet));
        expect(sheet.left, greaterThanOrEqualTo(safe.left));
        expect(sheet.right, lessThanOrEqualTo(safe.right));
        expect(sheet.top, greaterThanOrEqualTo(safe.top));
        expect(sheet.bottom, lessThanOrEqualTo(safe.bottom));
        await t.ensureVisible(find.text('Cari konumu göndər'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        entryDialog(
          context,
          title: 'Yeni paylaşım',
          fields: [line('body', 'Ətraflı yaz', lines: 4)],
          save: (_) async {},
        );
        await t.pumpAndSettle();
        // Keyboard consumes the bottom inset, as on physical phones.
        t.view.padding = FakeViewPadding(
          top: sample.insets.top,
          left: sample.insets.left,
          right: sample.insets.right,
        );
        t.view.viewInsets = FakeViewPadding(
          bottom: sample.size.height > 500 ? 300 : 150,
        );
        await t.pumpAndSettle();
        final editor = t.getRect(
          find
              .descendant(
                of: find.byType(Dialog),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(editor.top, greaterThanOrEqualTo(safe.top));
        expect(
          editor.bottom,
          lessThanOrEqualTo(sample.size.height - t.view.viewInsets.bottom),
        );
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox.shrink());
        api.dispose();
      },
    );
  }
}
