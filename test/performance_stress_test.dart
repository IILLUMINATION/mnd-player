import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnd_player/mnd_player.dart';

final String _mixedMarkdown = '''
## Заголовок
[color=#FF0000]Красный акцент[/color] и **жирный** текст с [ссылкой](https://example.com).
1. Первый пункт списка
2. Второй пункт с *курсивом*
- Маркированный пункт
- Ещё один с [color=#00FF00]зелёным[/color]
> Цитата для проверки блокквота
```dart
final answer = 42;
print(answer);
```
Обычный длинный текст для проверки переноса строк и того, как LayoutBuilder
справляется с перемериванием: здесь должно быть достаточно символов, чтобы
текст занял минимум три строки в превью и заставил редактор посчитать высоту.
''';

void main() {
  testWidgets(
      '30 превью + чат в unbounded-списке: рендер, скролл и смена текста',
      (tester) async {
    final texts = List.generate(30, (i) => '**Сообщение $i:** $_mixedMarkdown');

    final stopwatch = Stopwatch()..start();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView.builder(
            itemCount: texts.length,
            itemBuilder: (context, i) => MeanderMarkdownView(
              markdown: texts[i],
              padding: const EdgeInsets.all(8),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final buildTime = stopwatch.elapsed;

    stopwatch
      ..reset()
      ..start();
    for (var i = 0; i < 30; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, -200));
      await tester.pump();
    }
    final scrollTime = stopwatch.elapsed;

    stopwatch
      ..reset()
      ..start();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView.builder(
            itemCount: texts.length,
            itemBuilder: (context, i) => MeanderMarkdownView(
              markdown: i == 0 ? '[color=#0000FF]новый текст[/color]' : texts[i],
              padding: const EdgeInsets.all(8),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final updateTime = stopwatch.elapsed;

    // Принудительные перераскладки всего дерева (аналог анимаций/переходов).
    stopwatch
      ..reset()
      ..start();
    for (var i = 0; i < 8; i++) {
      tester.view.physicalSize = Size(
        800.0 * (i.isEven ? 1.0 : 1.05),
        1200.0 * (i.isEven ? 1.0 : 1.05),
      );
      tester.view.devicePixelRatio = 1.0;
      await tester.pump();
    }
    final relayoutTime = stopwatch.elapsed;
    tester.view.resetPhysicalSize();
    await tester.pump();

    // ignore: avoid_print
    print('BENCH: build=$buildTime scroll=$scrollTime update=$updateTime relayout=$relayoutTime');
    expect(tester.takeException(), isNull);
    // Щедрый верхний предел: лаги/ассерты вылезли бы как ошибки выше,
    // а тайминги нужны для сравнения до/после фикса layout'а.
    expect(buildTime + scrollTime + updateTime + relayoutTime,
        lessThan(const Duration(seconds: 30)));
  });
}
