import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_store.dart';
import '../core/l10n.dart';
import '../core/widget_bridge.dart';
import '../core/widget_data.dart';
import '../widgets/common.dart';
import '../widgets/transaction_editor.dart';

/// 小组件全家福预览：8 类内容与 14 种规格，使用与原生端同一份快照数据。
class WidgetsScreen extends StatelessWidget {
  const WidgetsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final contents = WidgetDataBuilder.buildContents(store, l10n: l10n);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('widgets_title'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
            children: [
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.widgets_outlined,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            l10n.t('widgets_subtitle'),
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      l10n.t(
                        theme.platform == TargetPlatform.iOS
                            ? 'widgets_add_hint_ios'
                            : 'widgets_add_hint',
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.55,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.t('widgets_follow_note'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.55,
                        ),
                      ),
                    ),
                    if (WidgetBridge.supported) ...[
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: () async {
                          await WidgetBridge.sync(store);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(l10n.t('widgets_synced'))),
                          );
                        },
                        icon: const Icon(Icons.sync_rounded, size: 18),
                        label: Text(l10n.t('widgets_sync')),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text(
                l10n.t('widgets_section_types'),
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  for (final kind in WidgetKind.values)
                    _WidgetPreviewCard(
                      content: contents[kind]!,
                      spec: const WidgetSizeSpec(4, 3),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              Text(
                l10n.t('widgets_section_sizes'),
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 6),
              Text(
                l10n.t('widgets_size_platform_note'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final spec in kWidgetSizes)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            spec.label,
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            l10n.t('widgets_size_hint', {
                              'c': '${spec.columns}',
                              'r': '${spec.rows}',
                              'n': '${spec.rowCapacity}',
                            }),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.55,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 单个小组件预览，与 Android RemoteViews 和 iOS WidgetKit 共用内容结构。
class _WidgetPreviewCard extends StatelessWidget {
  final WidgetContent content;
  final WidgetSizeSpec spec;

  const _WidgetPreviewCard({required this.content, required this.spec});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = Color(context.read<AppStore>().settings.themeColor);
    final secondary = theme.colorScheme.onSurface.withValues(alpha: 0.55);
    final lines = content.lines.take(spec.rowCapacity).toList();

    return Container(
      width: 250,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(height: 3, color: accent),
          const SizedBox(height: 8),
          Text(
            content.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(color: secondary),
          ),
          if (content.value.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              content.value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: accent,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
          if (content.caption.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              content.caption,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: secondary),
            ),
          ],
          if (content.progress != null && spec.showProgress) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: content.progress!.clamp(0.0, 1.0),
                minHeight: 4,
                backgroundColor: theme.colorScheme.outlineVariant,
                valueColor: AlwaysStoppedAnimation(accent),
              ),
            ),
            if ((content.progressText ?? '').isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                content.progressText!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: secondary,
                  fontSize: 10,
                ),
              ),
            ],
          ],
          for (final line in lines) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    line.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: secondary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(line.value, style: theme.textTheme.bodySmall),
              ],
            ),
          ],
          if (content.quickAdd) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonal(
                onPressed: () => showTransactionEditor(context),
                child: Text('＋ ${L10n.of(context).t('home_quick_add')}'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
