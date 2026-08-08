import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnd_player/mnd_player.dart';

void _collectSpans(TextSpan span, List<(String, TextStyle?)> out) {
  if (span.text != null && span.text!.isNotEmpty) {
    out.add((span.text!, span.style));
  }
  for (final child in span.children ?? const <InlineSpan>[]) {
    if (child is TextSpan) _collectSpans(child, out);
  }
}

String _allText(WidgetTester tester) {
  final spans = <(String, TextStyle?)>[];
  for (final rt in tester.widgetList<RichText>(find.byType(RichText))) {
    _collectSpans(rt.text as TextSpan, spans);
  }
  return spans.map((s) => s.$1).join('\n');
}

void main() {
  testWidgets('смена markdown пересоздаёт рендер без падений', (tester) async {
    Widget view(String md) => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: MeanderMarkdownView(markdown: md),
        ),
      ),
    );

    await tester.pumpWidget(view('первый абзац\n\nвторой абзац'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(view('новый текст с [color=#FF0000]цветом[/color]'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final text = _allText(tester);
    expect(text, contains('новый текст с'));
    expect(text, contains('цветом'));
  });

  testWidgets('множество вью одновременно и смена текста у одной из них', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Column(
          children: [
            for (var i = 0; i < 5; i++)
              Expanded(child: MeanderMarkdownView(markdown: 'блок $i')),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      MaterialApp(
        home: Column(
          children: [
            for (var i = 0; i < 5; i++)
              Expanded(
                child: MeanderMarkdownView(
                  markdown: i == 3 ? 'блок 3 обновлён' : 'блок $i',
                ),
              ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('пустой и кривой markdown не роняют рендер', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: MeanderMarkdownView(markdown: '')),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      MaterialApp(home: MeanderMarkdownView(markdown: '\n\n```\n')),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('тап по node:// ссылке зовёт meanderNodeLinkHandler',
      (tester) async {
    final tapped = <String>[];
    meanderNodeLinkHandler = (nodeId) => tapped.add(nodeId);
    addTearDown(() => meanderNodeLinkHandler = null);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MeanderMarkdownView(
            markdown: 'обычный [нажми меня](node://abc-123) текст',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText().contains('нажми меня'),
      ),
    );
    await tester.pumpAndSettle();

    expect(tapped, ['abc-123'],
        reason: 'тап по node:// ссылке не дошёл до обработчика');
  });
}
