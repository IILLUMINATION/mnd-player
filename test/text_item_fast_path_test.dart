import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnd_core/mnd_core.dart';
import 'package:mnd_player/mnd_player.dart';
import 'package:mnd_player/widgets/content_display_factory.dart';

/// Быстрый путь рендера: обычный однострочный текст не должен тащить
/// AppFlowyEditor (MeanderMarkdownView) на каждый айтем — это была
/// главная причина тормозов первого кадра после markdown-интеграции.
void main() {
  Widget wrap(ContentItem item) => ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: TextItemWidget(
              item: item,
              questId: 'test-quest',
              onNavigateToNode: (_) {},
            ),
          ),
        ),
      );

  testWidgets('простой текст рендерится обычным Text без MeanderMarkdownView',
      (tester) async {
    await tester.pumpWidget(
      wrap(ContentItem(
        id: '1',
        type: 'text',
        text: 'Простой диалог без разметки',
      )),
    );
    await tester.pump();
    expect(find.byType(Text), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is Text && w.data == 'Простой диалог без разметки',
      ),
      findsOneWidget,
    );
    expect(find.byType(MeanderMarkdownView), findsNothing,
        reason: 'простой текст не должен создавать AppFlowyEditor');
  });

  testWidgets('markdown-сигналы уводят в MeanderMarkdownView',
      (tester) async {
    for (final md in [
      '**жирный текст**',
      'обычный [color=#FF0000]красный[/color]',
      'ссылка [на ноду](node://abc)',
      '- список',
      '> цитата',
      'строчка\nвторая строка',
      '`код`',
    ]) {
      await tester.pumpWidget(
        wrap(ContentItem(id: '1', type: 'text', text: md)),
      );
      await tester.pump();
      expect(
        find.byType(MeanderMarkdownView),
        findsOneWidget,
        reason: '"$md" должен рендериться через MeanderMarkdownView',
      );
      // Чтобы следующий кейс не накладывался на старый рендер.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }
  });
}
