import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nox/core/widgets/nox_poster.dart';

void main() {
  setUpAll(() async {
    final loader = FontLoader('Archivo')
      ..addFont(Future.value(ByteData.sublistView(
          File('assets/fonts/Archivo.ttf').readAsBytesSync())));
    await loader.load();
  });

  testWidgets('every sentence stays whole and inside its box', (t) async {
    for (final text in [
      'A',
      'Gece.',
      'Haritasız gezerim. Kaybolmak en iyi plan.',
      'Çekoslovakyalılaştıramadıklarımızdan mısın sen de',
      List.filled(25, 'abc').join(' '),
      'x' * 100,
    ]) {
      for (final box in const [
        Size(350, 500),
        Size(280, 150),
        Size(700, 300)
      ]) {
        final layout = NoxPosterLayout.of(text, box);
        expect(layout.lines.map((l) => l.text).join(' '), text);
        expect(layout.height, lessThanOrEqualTo(box.height + 1),
            reason: '$text $box');
        for (final line in layout.lines) {
          expect(line.size, greaterThan(4));
        }
      }
    }
  });

  testWidgets('an empty sentence draws nothing', (t) async {
    expect(NoxPosterLayout.of('  ', const Size(300, 300)).lines, isEmpty);
  });
}
