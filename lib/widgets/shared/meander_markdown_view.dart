import 'package:appflowy_editor/appflowy_editor.dart';
import 'package:flutter/material.dart';
import 'package:mnd_player/markdown/meander_markdown_codec.dart';
import 'package:mnd_player/widgets/shared/meander_block_builders.dart';
import 'package:url_launcher/url_launcher_string.dart';

/// Хук навигации по `node://` ссылкам внутри read-only рендера.
///
/// Игра устанавливает его на экране квеста и сбрасывает в null
/// при закрытии — чтобы ссылки в редакторе не навигировали «из-под» игры.
void Function(String nodeId)? meanderNodeLinkHandler;

/// Read-only рендер markdown тем же кодеком, что и редактор
/// ([meanderMarkdownToDocument] + [AppFlowyEditor]).
///
/// Полное совпадение картинки «редактор ⇄ игра»: те же блоки, тот же
/// парсер, цветной текст `[color=#HEX]…[/color]` и плагин-блоки
/// (code/link_preview/video) рендерятся лёгкими билдерами без media_kit.
class MeanderMarkdownView extends StatefulWidget {
  const MeanderMarkdownView({
    super.key,
    required this.markdown,
    this.baseStyle,
    this.textAlign = TextAlign.start,
    this.padding = EdgeInsets.zero,
  });

  final String markdown;

  /// Базовый стиль текста (цвет/шрифт/размер). Цвет из [TextStyle] идёт
  /// в общий стиль редактора (фолбэк для неокрашенных раннеров), а не
  /// в конфигурацию блока — иначе он затирал бы font_color из delta
  /// (цветной текст `[color=#HEX]`).
  final TextStyle? baseStyle;

  final TextAlign textAlign;

  final EdgeInsets padding;

  @override
  State<MeanderMarkdownView> createState() => _MeanderMarkdownViewState();
}

class _MeanderMarkdownViewState extends State<MeanderMarkdownView> {
  late EditorState _editorState;

  @override
  void initState() {
    super.initState();
    _editorState = _createEditorState(widget.markdown);
    // Единственная точка перехвата тапов по ссылкам в AppFlowy
    // (декоратор текста зовёт editorLaunchUrl, см. default_text_span_
    // decorator_for_attribute.dart: !editable => открыть сразу).
    // Функция top-level: не привязана к инстансу — установка глобалки
    // каждым вью не создаёт гонок и висячих замыканий.
    editorLaunchUrl = _handleHref;
  }

  @override
  void didUpdateWidget(MeanderMarkdownView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.markdown != widget.markdown) {
      final stale = _editorState;
      _editorState = _createEditorState(widget.markdown);
      // Старый EditorState ещё держится services старого AppFlowyEditor,
      // который AppFlowy НЕ умеет переключать (didUpdateWidget у него
      // только переинициализирует renderer). Поэтому ребёнок ремоунтится
      // по ключу в build, а старый стейт диспозим ПОСЛЕ кадра, когда
      // старое поддерево гарантированно размонтировано.
      WidgetsBinding.instance.addPostFrameCallback((_) => stale.dispose());
    }
  }

  @override
  void dispose() {
    // Глобал держит замыкание на этот State (а с ним — EditorState с
    // документом). Сбрасываем, только если он всё ещё указывает на нас,
    // чтобы не отнять перехват у живого вью.
    if (identical(editorLaunchUrl, _handleHref)) {
      editorLaunchUrl = safeLaunchUrl;
    }
    _editorState.dispose();
    super.dispose();
  }

  EditorState _createEditorState(String markdown) {
    Document document;
    try {
      document = meanderMarkdownToDocument(markdown);
    } catch (_) {
      // Кривой/кастомный markdown — падаем в пустой документ.
      document = Document.blank();
    }
    // Пустой документ без единой ноды не даёт поставить курсор —
    // гарантируем хотя бы один пустой paragraph.
    if (document.root.children.isEmpty) {
      document.insert([0], [paragraphNode()]);
    }
    return EditorState(document: document);
  }

  Future<bool> _handleHref(String? href) async {
    final uri = Uri.tryParse(href ?? '');
    if (uri == null) {
      return false;
    }
    if (uri.scheme.toLowerCase() == 'node') {
      final handler = meanderNodeLinkHandler;
      if (handler != null) {
        handler(_extractNodeId(uri));
      }
      return true;
    }
    final target = href?.trim();
    if (target != null && target.isNotEmpty && await canLaunchUrlString(target)) {
      await launchUrlString(target);
      return true;
    }
    return false;
  }

  String _extractNodeId(Uri uri) {
    String candidate = '';
    if (uri.host.isNotEmpty && uri.path.isNotEmpty) {
      candidate = '${uri.host}${uri.path}';
    } else if (uri.host.isNotEmpty) {
      candidate = uri.host;
    } else {
      candidate = uri.path;
    }
    if (candidate.startsWith('/')) {
      candidate = candidate.substring(1);
    }
    return Uri.decodeComponent(candidate);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final base = widget.baseStyle ?? const TextStyle();
    return AppFlowyEditor(
      // Ремаунт при смене текста: AppFlowy не умеет переключать
      // editorState через didUpdateWidget (services остаются на старом).
      key: ValueKey(widget.markdown),
      editorState: _editorState,
      editable: false,
      autoFocus: false,
      disableSelectionService: true,
      disableKeyboardService: true,
      disableScrollService: true,
      shrinkWrap: true,
      editorStyle: EditorStyle.mobile(
        padding: widget.padding,
        cursorColor: Colors.transparent,
        dragHandleColor: Colors.transparent,
        selectionColor: Colors.transparent,
        textStyleConfiguration: TextStyleConfiguration(
          text: base.copyWith(color: base.color ?? scheme.onSurface),
        ),
      ).copyWith(
        // Mobile-декоратор (дефолт EditorStyle.mobile) при тапе по ссылке
        // зовёт safeLaunchUrl напрямую: node:// никуда не ведёт, и
        // глобальный editorLaunchUrl (перехват node:// в _handleHref)
        // вообще не вызывается. Десктопный декоратор идёт через
        // editorLaunchUrl — он и нужен read-only вьюхе.
        textSpanDecorator: defaultTextSpanDecoratorForAttribute,
      ),
      blockComponentBuilders: {
        ...standardBlockComponentBuilderMap,
        ParagraphBlockKeys.type: ParagraphBlockComponentBuilder(
          configuration: BlockComponentConfiguration(
            // ВНИМАНИЕ: цвет здесь задавать НЕЛЬЗЯ ни в каком виде — стиль
            // применяется декоратором ПОСЛЕ атрибутов (updateTextStyle →
            // combine) и любой color (в т.ч. из baseStyle!) затирал бы
            // font_color из delta (цветной текст). Поэтому берём baseStyle
            // БЕЗ поля color: copyWith(color: null) его не очищает —
            // null-аргумент означает «не трогать».
            textStyle: (node, {textSpan}) => _styleWithoutColor(base).copyWith(
              fontSize: base.fontSize ?? 15,
              height: base.height ?? 1.5,
            ),
            textAlign: (_) => widget.textAlign,
          ),
        ),
        meanderCodeBlockType: MeanderCodeBlockComponentBuilder(),
        meanderLinkPreviewType: MeanderLinkPreviewBlockComponentBuilder(),
        meanderVideoType: MeanderVideoBlockComponentBuilder(),
      },
    );
  }
}

/// Копия [style] без поля color.
///
/// [TextStyle.copyWith] не умеет «обнулить» свойство: null-аргумент
/// означает «не трогать». А стиль блока накладывается декоратором
/// поверх атрибутов delta (updateTextStyle → combine), поэтому любой
/// унаследованный цвет (напр. белый из baseStyle игры) затирал бы
/// `[color=#HEX]` в отрендеренном тексте.
TextStyle _styleWithoutColor(TextStyle style) => TextStyle(
      fontSize: style.fontSize,
      height: style.height,
      fontFamily: style.fontFamily,
      fontFamilyFallback: style.fontFamilyFallback,
      fontWeight: style.fontWeight,
      fontStyle: style.fontStyle,
      letterSpacing: style.letterSpacing,
      wordSpacing: style.wordSpacing,
      textBaseline: style.textBaseline,
      decoration: style.decoration,
      decorationColor: style.decorationColor,
      decorationStyle: style.decorationStyle,
      decorationThickness: style.decorationThickness,
      shadows: style.shadows,
      fontFeatures: style.fontFeatures,
      fontVariations: style.fontVariations,
      locale: style.locale,
    );
