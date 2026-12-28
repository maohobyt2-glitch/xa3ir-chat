import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xa3ir_chat/ui.dart';

Widget app(Widget child) => MaterialApp(
    home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: Center(child: child))));

Widget button(Future<dynamic> Function() action) => app(Busy(
    action: action, builder: (tap, busy) => FilledButton(onPressed: tap, child: busy ? spinner : const Text('نشر'))));

void main() {
  testWidgets('الضغط المتكرر ينفذ العملية مرة واحدة', (t) async {
    var calls = 0;
    final done = Completer<void>();
    await t.pumpWidget(button(() {
      calls++;
      return done.future;
    }));
    await t.tap(find.byType(FilledButton));
    await t.tap(find.byType(FilledButton));
    await t.pump();
    await t.tap(find.byType(FilledButton));
    expect(calls, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    done.complete();
    await t.pumpAndSettle();
    expect(find.text('نشر'), findsOneWidget);
  });

  for (final answer in {'إلغاء': false, 'حذف': true}.entries) {
    testWidgets('تأكيد الحذف: ${answer.key}', (t) async {
      bool? result;
      await t.pumpWidget(app(Builder(
          builder: (c) => TextButton(
              onPressed: () async => result = await confirmDelete(c, 'ستُحذف التغريدة'),
              child: const Text('افتح')))));
      await t.tap(find.text('افتح'));
      await t.pumpAndSettle();
      expect(find.text('ستُحذف التغريدة'), findsOneWidget);
      await t.tap(find.text(answer.key));
      await t.pumpAndSettle();
      expect(result, answer.value);
    });
  }

  testWidgets('نافذة التأكيد على عرض 360 مع لوحة المفاتيح ونص طويل', (t) async {
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    t.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(t.view.reset);
    await t.pumpWidget(app(Builder(
        builder: (c) => TextButton(
            onPressed: () => confirmDelete(c, 'سيُحذف هذا التعليق: ${'كلام طويل جداً 😂 ' * 40}'),
            child: const Text('افتح')))));
    await t.tap(find.text('افتح'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('حذف').hitTestable(), findsOneWidget);
    expect(find.text('إلغاء').hitTestable(), findsOneWidget);
  });
}
