import 'package:appflowy_editor/appflowy_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnd_player/mnd_player.dart';

void _collectSpans(InlineSpan span, List<(String, TextStyle?)> out) {
  if (span is TextSpan) {
    if (span.text != null && span.text!.isNotEmpty) {
      out.add((span.text!, span.style));
    }
    for (final child in span.children ?? const <InlineSpan>[]) {
      _collectSpans(child, out);
    }
  }
}

List<(String, TextStyle?)> _renderedSpans(WidgetTester tester) {
  final spans = <(String, TextStyle?)>[];
  for (final rt in tester.widgetList<RichText>(find.byType(RichText))) {
    _collectSpans(rt.text, spans);
  }
  return spans;
}

void main() {
  testWidgets('рендер красит [color=#HEX] 6-значным hex', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MeanderMarkdownView(
            markdown: '[color=#FF0000]красный[/color] обычный',
          ),
        ),
      ),
    );
    await tester.pump();
    final spans = _renderedSpans(tester);
    expect(
      spans.any(
        (s) => s.$1 == 'красный' && s.$2?.color == const Color(0xFFFF0000),
      ),
      isTrue,
      reason: 'не найден красный текст: $spans',
    );
    expect(
      spans.any(
        (s) => s.$1 == ' обычный' && s.$2?.color != const Color(0xFFFF0000),
      ),
      isTrue,
    );
  });

  testWidgets('рендер красит 8-значным hex с альфой', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MeanderMarkdownView(
            markdown: '[color=#80FF0000]полупрозрачный[/color]',
          ),
        ),
      ),
    );
    await tester.pump();
    final spans = _renderedSpans(tester);
    expect(
      spans.any(
        (s) => s.$1 == 'полупрозрачный' && s.$2?.color == const Color(0x80FF0000),
      ),
      isTrue,
      reason: 'не найден полупрозрачный текст: $spans',
    );
  });

  testWidgets('рендер красит цвет с жирным внутри', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MeanderMarkdownView(
            markdown: '[color=#1AEDE1]**Инвентарь и предметы**[/color]',
          ),
        ),
      ),
    );
    await tester.pump();
    final spans = _renderedSpans(tester);
    expect(
      spans.any(
        (s) =>
            s.$1 == 'Инвентарь и предметы' &&
            s.$2?.color == const Color(0xFF1AEDE1) &&
            s.$2?.fontWeight == FontWeight.w700,
      ),
      isTrue,
      reason: 'не найден цветной жирный текст: $spans',
    );
  });

  test('round-trip: 6- и 8-значный цвет переживает doc → md → doc', () {
    for (final color in const ['#FF0000', '#80FF0000']) {
      final doc1 = meanderMarkdownToDocument('[color=$color]текст[/color]');
      final md = meanderDocumentToMarkdown(doc1);
      final doc2 = meanderMarkdownToDocument(md);
      final attrs = doc2.root.children.first.delta!.toList().first.attributes;
      expect(attrs?[AppFlowyRichTextKeys.textColor], color,
          reason: 'цвет $color потерялся: $md -> $attrs');
    }
  });

  test('encode нормализует 0x-префикс AppFlowy-тулбара', () {
    final doc = Document.blank()
      ..insert([0], [
        paragraphNode(
          delta: Delta()..insert('тест', attributes: {
            AppFlowyRichTextKeys.textColor: '0xFF0000',
          }),
        ),
      ]);
    final md = meanderDocumentToMarkdown(doc);
    expect(md, contains('[color=#FF0000]тест[/color]'));
    final back = meanderMarkdownToDocument(md);
    final attrs = back.root.children.first.delta!.toList().first.attributes;
    expect(attrs?[AppFlowyRichTextKeys.textColor], '#FF0000');
  });

  test('encode раскрывает JSON-обёртку старых данных', () {
    final doc = Document.blank()
      ..insert([0], [
        paragraphNode(
          delta: Delta()..insert('тест', attributes: {
            AppFlowyRichTextKeys.textColor: '"#FF0000"',
          }),
        ),
      ]);
    final md = meanderDocumentToMarkdown(doc);
    expect(md, contains('[color=#FF0000]тест[/color]'));
  });

  testWidgets('битый [color= не роняет вью', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MeanderMarkdownView(
            markdown: '[color=#FF0000]незакрытый [b]текст[/color] [color=xyz]',
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  // Регрессия: раньше блок-стиль параграфа наследовал color из baseStyle
  // (base.copyWith(color: null) его НЕ очищает) и декоратор combine
  // затирал font_color из delta — в игре (baseStyle: белый) цветной
  // текст [color=#HEX] отображался обычным белым.
  group('с baseStyle (как в игре)', () {
    final gameBaseStyle = TextStyle(
      color: Colors.white,
      fontSize: 16.0,
      height: 1.35,
      fontFamily: 'Roboto',
    );

    testWidgets('цвет не затирается белым из baseStyle', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MeanderMarkdownView(
              markdown: '[color=#FF0000]красный[/color] обычный',
              baseStyle: gameBaseStyle,
            ),
          ),
        ),
      );
      await tester.pump();
      final spans = _renderedSpans(tester);
      expect(
        spans.any(
          (s) => s.$1 == 'красный' && s.$2?.color == const Color(0xFFFF0000),
        ),
        isTrue,
        reason: 'baseStyle затёр цвет: $spans',
      );
      expect(
        spans.any(
          (s) => s.$1 == ' обычный' && s.$2?.color != const Color(0xFFFF0000),
        ),
        isTrue,
      );
    });

    testWidgets('жирный внутри цвета тоже переживает baseStyle', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MeanderMarkdownView(
              markdown: '[color=#1AEDE1]**Инвентарь**[/color]',
              baseStyle: gameBaseStyle,
            ),
          ),
        ),
      );
      await tester.pump();
      final spans = _renderedSpans(tester);
      expect(
        spans.any(
          (s) =>
              s.$1 == 'Инвентарь' &&
              s.$2?.color == const Color(0xFF1AEDE1) &&
              s.$2?.fontWeight == FontWeight.w700,
        ),
        isTrue,
        reason: 'baseStyle затёр цвет/жирность: $spans',
      );
    });

    testWidgets('реальный текст ноды с todo и цветами', (tester) async {
      // Точный текст из nodes.json (квест a0eb26a3, нода 1bd38924):
      // абзацы разделены пустыми строками, цвет — внутри todo-строки
      // и в обычных параграфах.
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MeanderMarkdownView(
              markdown: [
                'апррапр',
                '',
                '',
                'э',
                '',
                '',
                '`ролролролролролро`',
                '',
                '',
                '- [x] вап[color=#1E968A]пваап[/color]',
                '',
                '',
                'ыав[color=#45C3B7]аывы[/color]',
                '',
                '',
                '[color=#B3261E]tgfdfgdfgdfg[/color]',
                '',
              ].join('\n'),
              baseStyle: gameBaseStyle,
            ),
          ),
        ),
      );
      await tester.pump();
      final spans = _renderedSpans(tester);
      // Проверенная строка: вендорный todo-билдер (одинаково в редакторе и
      // игре) красит checked-айтем в grey + line-through — цвет не «теряется».
      expect(
        spans.any(
          (s) =>
              s.$1 == 'пваап' &&
              s.$2?.decoration == TextDecoration.lineThrough,
        ),
        isTrue,
        reason: 'checked-todo не получил strike: $spans',
      );
      // Обычные параграфы обязаны сохранить свои [color=#HEX].
      for (final (text, color) in [
        ('аывы', const Color(0xFF45C3B7)),
        ('tgfdfgdfgdfg', const Color(0xFFB3261E)),
      ]) {
        expect(
          spans.any((s) => s.$1 == text && s.$2?.color == color),
          isTrue,
          reason: '$text не найден с цветом $color: $spans',
        );
      }
    });
  });
}
