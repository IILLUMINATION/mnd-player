import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnd_player/mnd_player.dart';

void main() {
  test('parse probe', () {
    final doc = meanderMarkdownToDocument('- [ ] задача\n- [x] сделано\n- обычный пункт');
    for (final n in doc.root.children) {
      print('NODE: type=${n.type} attrs=${n.attributes}');
    }
  });

  testWidgets('render probe', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: MeanderMarkdownView(
          markdown: '- [ ] задача\n- [x] сделано\n- обычный пункт',
        ),
      ),
    ));
    await tester.pump();
    final types = tester.widgetList(find.byType(Checkbox)).length;
    final texts = tester
        .widgetList<Text>(find.descendant(
          of: find.byType(MeanderMarkdownView),
          matching: find.byType(Text),
        ))
        .map((t) => t.data)
        .toList();
    print('CHECKBOXES: $types');
    print('TEXTS: $texts');
  });
}
