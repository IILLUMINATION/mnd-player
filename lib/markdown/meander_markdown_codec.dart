import 'dart:convert';

import 'package:appflowy_editor/appflowy_editor.dart';
import 'package:markdown/markdown.dart' as md;
// Ключи и фабрики плагин-блоков. Значения совпадают с
// appflowy_editor_plugins (code/link_preview/video), чтобы старые .mnd
// файлы продолжали открываться, но сам пакет не нужен — блоки рендерятся
// лёгкими билдерами (meander_block_builders.dart) без media_kit.
const String meanderCodeBlockType = 'code';
const String meanderCodeLanguageKey = 'language';
const String meanderLinkPreviewType = 'link_preview';
const String meanderLinkPreviewUrlKey = 'url';
const String meanderVideoType = 'video';
const String meanderVideoUrlKey = 'url';

Node codeBlockNode({
  Delta? delta,
  String? language,
}) {
  final attributes = {
    'delta': (delta ?? Delta()).toJson(),
    meanderCodeLanguageKey: language,
  };
  return Node(
    type: meanderCodeBlockType,
    attributes: attributes,
  );
}

Node linkPreviewNode({required String url}) => Node(
      type: meanderLinkPreviewType,
      attributes: {meanderLinkPreviewUrlKey: url},
    );

Node videoBlockNode({String? src, double? width}) {
  final attributes = {
    meanderVideoUrlKey: src,
    if (width != null) 'width': width,
  };
  return Node(
    type: meanderVideoType,
    attributes: attributes,
  );
}


/// Инлайн-синтаксис Meander `[color=#HEX]…[/color]`.
///
/// На входе: разметка цветного текста, хранимая в markdown ноды.
/// На выходе: md.Element с атрибутом `font_color` — AppFlowy-рендерер
/// покажет такой текст цветным прямо в редакторе.
///
/// Атрибут кладётся JSON-кодированным: штатный [DeltaMarkdownDecoder]
/// принимает для неизвестных тегов только JSON-значения (jsonDecode),
/// а в delta (и при рендере tryToColor) цвет живёт чистым hex — поэтому
/// jsonEncode здесь и даёт после разбора `#RRGGBB` без кавычек.
class MeanderColorInlineSyntax extends md.InlineSyntax {
  MeanderColorInlineSyntax()
      : super(
          r'\[color=(#[0-9A-Fa-f]{6}|#[0-9A-Fa-f]{8})\]([\s\S]*?)\[/color\]',
        );

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final color = match.group(1);
    final text = match.group(2);
    if (color == null || text == null) {
      return false;
    }
    // Внутри [color]…[/color] допускаются и другие inline-стили
    // (**жирный**, *курсив* и т.п.).
    final nested = md.InlineParser(text, parser.document).parse();
    final element = md.Element('color', nested);
    element.attributes[AppFlowyRichTextKeys.textColor] = jsonEncode(color);
    parser.addNode(element);
    return true;
  }
}

/// Кастомный parser параграфа для [documentToMarkdown]: штатный
/// [DeltaMarkdownEncoder] не выводит цвет в markdown, поэтому delta
/// кодируется самостоятельно с сохранением формата
/// `[color=#HEX]…[/color]` (см. [_encodeDelta]).
class MeanderTextNodeParser extends NodeParser {
  const MeanderTextNodeParser();

  @override
  String get id => ParagraphBlockKeys.type;

  @override
  String transform(Node node, DocumentMarkdownEncoder? encoder) {
    final delta = node.delta ?? (Delta()..insert(''));
    final children = encoder?.convertNodes(node.children, withIndent: true);
    String markdown = _encodeDelta(delta);
    if (markdown.isEmpty && children == null) {
      return '';
    } else if (node.findParent((element) => element.type == TableBlockKeys.type) == null) {
      markdown += '\n';
    }
    if (children != null && children.isNotEmpty) {
      markdown += children;
    }
    return markdown;
  }
}

/// Заголовок: `# текст` с сохранением `[color=#HEX]…[/color]`.
class MeanderHeadingNodeParser extends NodeParser {
  const MeanderHeadingNodeParser();

  @override
  String get id => HeadingBlockKeys.type;

  @override
  String transform(Node node, DocumentMarkdownEncoder? encoder) {
    final delta = node.delta ?? (Delta()..insert(''));
    final level = node.attributes[HeadingBlockKeys.level] as int? ?? 1;
    return '${'#' * level} ${_encodeDelta(delta)}\n';
  }
}

/// Чек-лист: `- [ ] текст` / `- [x] текст` с сохранением цвета.
class MeanderTodoListNodeParser extends NodeParser {
  const MeanderTodoListNodeParser();

  @override
  String get id => TodoListBlockKeys.type;

  @override
  String transform(Node node, DocumentMarkdownEncoder? encoder) {
    final delta = node.delta ?? (Delta()..insert(''));
    final checked =
        node.attributes[TodoListBlockKeys.checked] == true ? '- [x]' : '- [ ]';
    return '$checked ${_encodeDelta(delta)}\n';
  }
}

/// Маркированный список: `* текст` с сохранением цвета.
class MeanderBulletedListNodeParser extends NodeParser {
  const MeanderBulletedListNodeParser();

  @override
  String get id => BulletedListBlockKeys.type;

  @override
  String transform(Node node, DocumentMarkdownEncoder? encoder) {
    final delta = node.delta ?? (Delta()..insert(''));
    return '* ${_encodeDelta(delta)}\n';
  }
}

/// Нумерованный список: `1. текст` с сохранением цвета.
class MeanderNumberedListNodeParser extends NodeParser {
  const MeanderNumberedListNodeParser();

  @override
  String get id => NumberedListBlockKeys.type;

  @override
  String transform(Node node, DocumentMarkdownEncoder? encoder) {
    final delta = node.delta ?? (Delta()..insert(''));
    final number = node.attributes[NumberedListBlockKeys.number] ?? '1';
    return '$number. ${_encodeDelta(delta)}\n';
  }
}

/// Цитата: `> текст` с сохранением цвета.
class MeanderQuoteNodeParser extends NodeParser {
  const MeanderQuoteNodeParser();

  @override
  String get id => QuoteBlockKeys.type;

  @override
  String transform(Node node, DocumentMarkdownEncoder? encoder) {
    final delta = node.delta ?? (Delta()..insert(''));
    return '> ${_encodeDelta(delta)}\n';
  }
}

/// Таблица: `|…|`-разметка, ячейки кодируются через [_encodeDelta],
/// чтобы цвет внутри ячеек не терялся (штатный [TableNodeParser]
/// использует DeltaMarkdownEncoder без поддержки цвета).
class MeanderTableNodeParser extends NodeParser {
  const MeanderTableNodeParser();

  @override
  String get id => TableBlockKeys.type;

  @override
  String transform(Node node, DocumentMarkdownEncoder? encoder) {
    final rowsLen = node.attributes['rowsLen'] as int? ?? 0;
    final colsLen = node.attributes['colsLen'] as int? ?? 0;
    String result = '';

    for (var i = 0; i < rowsLen; i++) {
      for (var j = 0; j < colsLen; j++) {
        final cell = _getCellNode(node, j, i);
        if (cell == null) continue;
        String cellStr = '|${_encodeCell(cell)}';
        cellStr = cellStr == '|' ? '| ' : cellStr;
        result += j == colsLen - 1 ? '$cellStr|\n' : cellStr;
      }
    }
    if (result.isEmpty) return '';
    result = result.substring(0, result.length - 1);

    String tableMark = '';
    for (var j = 0; j < colsLen; j++) {
      tableMark += j == colsLen - 1 ? '|-|' : '|-';
    }

    final List<String> lines = result.split('\n');
    lines.insert(1, tableMark);
    result = lines.join('\n');

    return node.next == null ? result : '$result\n';
  }
}

/// Ячейка таблицы — page-нода с параграфами; кодируем каждый
/// параграф с сохранением цвета (формат совпадает со штатным
/// [TableNodeParser]).
String _encodeCell(Node cell) => cell.children
    .map((n) => '${_encodeDelta(n.delta ?? (Delta()..insert('')))}\n')
    .join();

Node? _getCellNode(Node tableNode, int col, int row) {
  for (final child in tableNode.children) {
    if (child.attributes[TableCellBlockKeys.colPosition] == col &&
        child.attributes[TableCellBlockKeys.rowPosition] == row) {
      return child;
    }
  }
  return null;
}

// Маркеры Meander для блоков плагинов в markdown.
const String _linkPreviewAlt = 'meander-link-preview';
const String _videoAlt = 'meander-video';

/// Кодовый блок (плагин): ` ```language\nкод\n``` `.
class MeanderCodeBlockNodeParser extends NodeParser {
  const MeanderCodeBlockNodeParser();

  @override
  String get id => meanderCodeBlockType;

  @override
  String transform(Node node, DocumentMarkdownEncoder? encoder) {
    final delta = node.delta ?? (Delta()..insert(''));
    final language =
        node.attributes[meanderCodeLanguageKey] as String? ?? '';
    return '```$language\n${delta.toPlainText()}\n```\n';
  }
}

/// Link Preview блок (плагин): `![meander-link-preview](url)`.
class MeanderLinkPreviewNodeParser extends NodeParser {
  const MeanderLinkPreviewNodeParser();

  @override
  String get id => meanderLinkPreviewType;

  @override
  String transform(Node node, DocumentMarkdownEncoder? encoder) {
    final url = node.attributes[meanderLinkPreviewUrlKey] as String? ?? '';
    return '![$_linkPreviewAlt]($url)\n';
  }
}

/// Видео-блок (плагин): `![meander-video](src)`.
class MeanderVideoBlockNodeParser extends NodeParser {
  const MeanderVideoBlockNodeParser();

  @override
  String get id => meanderVideoType;

  @override
  String transform(Node node, DocumentMarkdownEncoder? encoder) {
    final src = node.attributes[meanderVideoUrlKey] as String? ?? '';
    return '![$_videoAlt]($src)\n';
  }
}

/// Декодирует ```-блок в code-ноду плагина.
class MeanderCodeBlockParser extends CustomMarkdownParser {
  const MeanderCodeBlockParser();

  @override
  List<Node> transform(
    md.Node element,
    List<CustomMarkdownParser> parsers, {
    MarkdownListType listType = MarkdownListType.unknown,
    int? startNumber,
  }) {
    if (element is! md.Element || element.tag != 'pre') {
      return [];
    }
    md.Element? code;
    for (final child in element.children ?? const <md.Node>[]) {
      if (child is md.Element && child.tag == 'code') {
        code = child;
        break;
      }
    }
    final text = code?.textContent ?? element.textContent;
    var language = '';
    final codeClass = code?.attributes['class'];
    if (codeClass != null && codeClass.startsWith('language-')) {
      language = codeClass.substring('language-'.length);
    }
    return [
      codeBlockNode(
        delta: Delta()..insert(text),
        language: language.isEmpty ? null : language,
      ),
    ];
  }
}

/// Декодирует `![meander-link-preview](url)` в link-preview-ноду плагина.
class MeanderLinkPreviewParser extends CustomMarkdownParser {
  const MeanderLinkPreviewParser();

  @override
  List<Node> transform(
    md.Node element,
    List<CustomMarkdownParser> parsers, {
    MarkdownListType listType = MarkdownListType.unknown,
    int? startNumber,
  }) {
    if (element is! md.Element ||
        element.tag != 'img' ||
        element.attributes['alt'] != _linkPreviewAlt) {
      return [];
    }
    final url = element.attributes['src'] ?? '';
    if (url.isEmpty) return [];
    return [linkPreviewNode(url: url)];
  }
}

/// Декодирует `![meander-video](src)` в видео-ноду плагина.
class MeanderVideoBlockParser extends CustomMarkdownParser {
  const MeanderVideoBlockParser();

  @override
  List<Node> transform(
    md.Node element,
    List<CustomMarkdownParser> parsers, {
    MarkdownListType listType = MarkdownListType.unknown,
    int? startNumber,
  }) {
    if (element is! md.Element ||
        element.tag != 'img' ||
        element.attributes['alt'] != _videoAlt) {
      return [];
    }
    final src = element.attributes['src'] ?? '';
    if (src.isEmpty) return [];
    return [videoBlockNode(src: src)];
  }
}

/// Кодирует [Delta] в markdown, повторяя поведение штатного
/// [DeltaMarkdownEncoder] (bold/italic/strikethrough/underline/code/href)
/// и дополнительно оборачивая сегменты с цветом в
/// `[color=#HEX]…[/color]`.
///
/// Соседние сегменты с одинаковым цветом схлопываются в одну обёртку:
/// `[color=#F00]текст **жирный** текст[/color]`, а не три подряд идущих
/// `[color=#F00]…[/color]`.
String _encodeDelta(Delta delta) {
  final buffer = StringBuffer();
  final ops = <TextInsert>[];
  final iterator = delta.iterator;
  while (iterator.moveNext()) {
    final op = iterator.current;
    if (op is TextInsert) {
      ops.add(op);
    }
  }

  var i = 0;
  while (i < ops.length) {
    final rawColor =
        ops[i].attributes?[AppFlowyRichTextKeys.textColor] as String?;
    // Старые данные могли хранить JSON-обёртку `"#FF0000"` — раскрываем.
    final color = _normalizeColorHex(rawColor);
    if (color == null || color.isEmpty) {
      buffer.write(_encodeOp(ops[i]));
      i++;
      continue;
    }
    final group = <TextInsert>[];
    while (i < ops.length) {
      final c = _normalizeColorHex(
        ops[i].attributes?[AppFlowyRichTextKeys.textColor] as String?,
      );
      if (c != color) {
        break;
      }
      group.add(ops[i]);
      i++;
    }
    buffer.write('[color=$color]');
    for (final op in group) {
      buffer.write(_encodeOp(op));
    }
    buffer.write('[/color]');
  }
  return buffer.toString();
}

/// Приводит значение `font_color` из delta к каноничному `#RRGGBB[AA]`.
///
/// AppFlowy-тулбар/копипаст пишут `0xAARRGGBB` (см. [Color.toHex]),
/// а формат разметки понимает только `#`-префикс — иначе цвет выпадал
/// бы из regex при повторном парсинге. JSON-обёртка `"#FF0000"` от
/// старых версий кодека раскрывается здесь же.
String? _normalizeColorHex(String? raw) {
  if (raw == null || raw.isEmpty) return raw;
  var value = raw;
  if (value.startsWith('"')) {
    value = (jsonDecode(value) as String?) ?? value;
  }
  if (value.startsWith('0x') && value.length == 8 || value.startsWith('0x') && value.length == 10) {
    return '#${value.substring(2)}';
  }
  return value;
}

String _encodeOp(TextInsert op) {
  final attributes = op.attributes;
  if (attributes == null) {
    return op.text;
  }
  final buffer = StringBuffer();
  buffer.write(_prefixSyntax(attributes));
  final formula = attributes[BuiltInAttributeKey.formula] ?? '';
  if (formula is String && formula.isNotEmpty) {
    buffer.write(formula);
  } else {
    buffer.write(op.text);
  }
  buffer.write(_suffixSyntax(attributes));
  return buffer.toString();
}

String _prefixSyntax(Attributes attributes) {
  var syntax = '';

  if (attributes[BuiltInAttributeKey.bold] == true &&
      attributes[BuiltInAttributeKey.italic] == true) {
    syntax += '***';
  } else if (attributes[BuiltInAttributeKey.bold] == true) {
    syntax += '**';
  } else if (attributes[BuiltInAttributeKey.italic] == true) {
    syntax += '_';
  }

  if (attributes[BuiltInAttributeKey.strikethrough] == true) {
    syntax += '~~';
  }
  if (attributes[BuiltInAttributeKey.underline] == true) {
    syntax += '<u>';
  }
  if (attributes[BuiltInAttributeKey.code] == true) {
    syntax += '`';
  }

  if (attributes[BuiltInAttributeKey.href] != null) {
    syntax += '[';
  }

  if (attributes[BuiltInAttributeKey.formula] != null) {
    syntax += r'$';
  }

  return syntax;
}

String _suffixSyntax(Attributes attributes) {
  var syntax = '';

  final href = attributes[BuiltInAttributeKey.href];
  if (href != null) {
    syntax += ']($href)';
  }

  if (attributes[BuiltInAttributeKey.code] == true) {
    syntax += '`';
  }

  if (attributes[BuiltInAttributeKey.underline] == true) {
    syntax += '</u>';
  }

  if (attributes[BuiltInAttributeKey.strikethrough] == true) {
    syntax += '~~';
  }

  if (attributes[BuiltInAttributeKey.bold] == true &&
      attributes[BuiltInAttributeKey.italic] == true) {
    syntax += '***';
  } else if (attributes[BuiltInAttributeKey.bold] == true) {
    syntax += '**';
  } else if (attributes[BuiltInAttributeKey.italic] == true) {
    syntax += '_';
  }

  if (attributes[BuiltInAttributeKey.formula] != null) {
    syntax += r'$';
  }

  return syntax;
}

/// Markdown → [Document] с поддержкой `[color=#HEX]…[/color]`,
/// ```-блоков и meander-блоков плагинов.
Document meanderMarkdownToDocument(String markdown) {
  return markdownToDocument(
    markdown,
    inlineSyntaxes: [MeanderColorInlineSyntax()],
    markdownParsers: const [
      MeanderCodeBlockParser(),
      MeanderLinkPreviewParser(),
      MeanderVideoBlockParser(),
    ],
  );
}

/// [Document] → markdown с сохранением `[color=#HEX]…[/color]`.
///
/// Между блоками вставляется пустая строка (`\n\n`): без неё два соседних
/// абзаца кодируются как `A\nB` и при повторном открытии склеиваются в один
/// блок с переносом строки — разделение абзацев терялось бы.
String meanderDocumentToMarkdown(Document document) {
  return documentToMarkdown(
    document,
    customParsers: const [
      MeanderTextNodeParser(),
      MeanderHeadingNodeParser(),
      MeanderTodoListNodeParser(),
      MeanderBulletedListNodeParser(),
      MeanderNumberedListNodeParser(),
      MeanderQuoteNodeParser(),
      MeanderTableNodeParser(),
      MeanderCodeBlockNodeParser(),
      MeanderLinkPreviewNodeParser(),
      MeanderVideoBlockNodeParser(),
    ],
    lineBreak: '\n\n',
  );
}
