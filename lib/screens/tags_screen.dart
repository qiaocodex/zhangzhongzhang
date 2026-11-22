import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_store.dart';
import '../core/l10n.dart';
import '../core/models.dart';
import '../core/ui_utils.dart';
import '../widgets/common.dart';

class TagsScreen extends StatelessWidget {
  const TagsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final tags = store.data.tags;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('tag_manage')),
        actions: [
          IconButton(
            tooltip: l10n.t('tag_add'),
            onPressed: () => _openDialog(context),
            icon: const Icon(Icons.add_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
            children: [
              if (tags.isEmpty)
                SurfaceCard(
                  child: EmptyState(
                    icon: Icons.label_outline_rounded,
                    title: l10n.t('tag_empty'),
                    action: FilledButton(
                      onPressed: () => _openDialog(context),
                      child: Text(l10n.t('tag_add')),
                    ),
                  ),
                )
              else
                for (final tag in tags) ...[
                  SurfaceCard(
                    padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
                    onTap: () => _openDialog(context, tag: tag),
                    child: Row(
                      children: [
                        Container(
                          width: 10,
                          height: 34,
                          decoration: BoxDecoration(
                            color: colorOf(tag.colorValue),
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tag.name,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                l10n.t('settings_record_count', {
                                  'n':
                                      '${store.data.transactions.where((t) => t.tagIds.contains(tag.id)).length}',
                                }),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 10.5,
                                  color: theme.colorScheme.onSurface.withValues(
                                    alpha: 0.45,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        TagPill(tag: tag),
                        PopupMenuButton<String>(
                          iconSize: 18,
                          icon: Icon(
                            Icons.more_vert_rounded,
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.4,
                            ),
                          ),
                          onSelected: (value) async {
                            if (value == 'edit') {
                              await _openDialog(context, tag: tag);
                            } else {
                              final ok = await showConfirmDialog(
                                context,
                                title: l10n.t('action_delete'),
                                message: l10n.t('tag_delete_msg'),
                              );
                              if (!ok) return;
                              await store.deleteTag(tag.id);
                            }
                          },
                          itemBuilder: (context) => [
                            PopupMenuItem(
                              value: 'edit',
                              child: Text(l10n.t('action_edit')),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text(
                                l10n.t('action_delete'),
                                style: TextStyle(
                                  color: theme.colorScheme.error,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _openDialog(context),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(l10n.t('tag_add')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openDialog(BuildContext context, {TagItem? tag}) async {
    await showDialog<bool>(
      context: context,
      builder: (_) => _TagDialog(tag: tag),
    );
  }
}

class _TagDialog extends StatefulWidget {
  final TagItem? tag;

  const _TagDialog({this.tag});

  @override
  State<_TagDialog> createState() => _TagDialogState();
}

class _TagDialogState extends State<_TagDialog> {
  late final TextEditingController _name;
  late int _color;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.tag?.name ?? '');
    _color = widget.tag?.colorValue ?? kColorPalette.first;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final store = context.read<AppStore>();
    final l10n = L10n.of(context);
    final name = _name.text.trim();
    if (name.isEmpty) {
      showSnack(
        context,
        l10n.t('misc_input_required', {'field': l10n.t('tag_name')}),
      );
      return;
    }
    if (widget.tag == null) {
      await store.addTag(
        TagItem(id: newId('tag_'), name: name, colorValue: _color),
      );
    } else {
      final updated = widget.tag!
        ..name = name
        ..colorValue = _color;
      await store.updateTag(updated);
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(l10n.t(widget.tag == null ? 'tag_add' : 'tag_edit')),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              decoration: InputDecoration(
                labelText: l10n.t('tag_name'),
                hintText: l10n.t('tag_name_hint'),
              ),
            ),
            const SizedBox(height: 16),
            Text(l10n.t('label_color'), style: theme.textTheme.labelMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 9,
              runSpacing: 8,
              children: [
                for (final color in kColorPalette)
                  GestureDetector(
                    onTap: () => setState(() => _color = color),
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: colorOf(color),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _color == color
                              ? theme.colorScheme.onSurface
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: _color == color
                          ? const Icon(
                              Icons.check,
                              size: 13,
                              color: Colors.white,
                            )
                          : null,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.t('action_cancel')),
        ),
        FilledButton(onPressed: _save, child: Text(l10n.t('action_save'))),
      ],
    );
  }
}
