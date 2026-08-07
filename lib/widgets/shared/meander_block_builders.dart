import 'package:appflowy_editor/appflowy_editor.dart';
import 'package:flutter/material.dart';
import 'package:mnd_player/markdown/meander_markdown_codec.dart';
import 'package:url_launcher/url_launcher.dart';

/// Лёгкие read-only билдеры плагин-блоков (code/link_preview/video).
///
/// Заменяют appflowy_editor_plugins: тот тянет media_kit (нативные видео-
/// плееры), а здесь достаточно статичного рендера и открытия ссылок
/// наружу — этого хватает и игре, и редактору.
class MeanderCodeBlockComponentBuilder extends BlockComponentBuilder {
  MeanderCodeBlockComponentBuilder({super.configuration});

  @override
  BlockComponentWidget build(BlockComponentContext blockComponentContext) {
    return _MeanderCodeBlockWidget(
      node: blockComponentContext.node,
      configuration: configuration,
    );
  }

  @override
  BlockComponentValidate get validate =>
      (node) => node.type == meanderCodeBlockType;
}

class MeanderLinkPreviewBlockComponentBuilder extends BlockComponentBuilder {
  MeanderLinkPreviewBlockComponentBuilder({super.configuration});

  @override
  BlockComponentWidget build(BlockComponentContext blockComponentContext) {
    return _MeanderUrlCardWidget(
      icon: Icons.link_rounded,
      label: 'Превью ссылки',
      node: blockComponentContext.node,
      configuration: configuration,
    );
  }

  @override
  BlockComponentValidate get validate => (node) =>
      node.type == meanderLinkPreviewType &&
      (node.attributes[meanderLinkPreviewUrlKey] as String? ?? '').isNotEmpty;
}

class MeanderVideoBlockComponentBuilder extends BlockComponentBuilder {
  MeanderVideoBlockComponentBuilder({super.configuration});

  @override
  BlockComponentWidget build(BlockComponentContext blockComponentContext) {
    return _MeanderUrlCardWidget(
      icon: Icons.play_circle_rounded,
      label: 'Видео',
      node: blockComponentContext.node,
      configuration: configuration,
    );
  }

  @override
  BlockComponentValidate get validate => (node) =>
      node.type == meanderVideoType &&
      (node.attributes[meanderVideoUrlKey] as String? ?? '').isNotEmpty;
}

class _MeanderCodeBlockWidget extends BlockComponentStatelessWidget {
  const _MeanderCodeBlockWidget({
    required super.node,
    required super.configuration,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final code = node.delta?.toPlainText() ?? '';
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: SelectableText(
        code,
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 13,
          height: 1.4,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _MeanderUrlCardWidget extends BlockComponentStatelessWidget {
  const _MeanderUrlCardWidget({
    required this.icon,
    required this.label,
    required super.node,
    required super.configuration,
  });

  final IconData icon;
  final String label;

  String get _url => node.attributes[meanderLinkPreviewUrlKey] as String? ??
      node.attributes[meanderVideoUrlKey] as String? ??
      '';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final url = _url;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Material(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: () {
            final uri = Uri.tryParse(url);
            if (uri != null) {
              launchUrl(uri, mode: LaunchMode.externalApplication);
            }
          },
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(icon, size: 22, color: scheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        url,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: scheme.primary,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.open_in_new_rounded,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
