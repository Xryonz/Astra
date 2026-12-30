import 'package:flutter_test/flutter_test.dart';

Future<void> tocarVisivel(WidgetTester tester, Finder alvo, {bool warnIfMissed = true}) async {
  await tester.ensureVisible(alvo);
  await tester.pump();
  await tester.tap(alvo, warnIfMissed: warnIfMissed);
}
