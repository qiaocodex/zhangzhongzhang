import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_store.dart';
import '../core/l10n.dart';
import '../core/models.dart';
import '../core/ui_utils.dart';
import '../widgets/common.dart';

class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  TxnType _type = TxnType.expense;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final tops = store.topCategories(_type);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.t('category_manage')),
        actions: [
          IconButton(
            tooltip: l10n.t('category_add'),
            onPressed: () => _openDialog(context),
            icon: const Icon(Icons.add_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<TxnType>(
                    segments: [
                      ButtonSegment(
                        value: TxnType.expense,
                        icon: const Icon(Icons.south_west_rounded, size: 16),
                        label: Text(l10n.t('category_expense')),
                      ),
                      ButtonSegment(
                        value: TxnType.income,
                        icon: const Icon(Icons.north_east_rounded, size: 16),
                        label: Text(l10n.t('category_income')),
                      ),
                    ],
                    selected: {_type},
                    onSelectionChanged: (s) => setState(() => _type = s.first),
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
                  children: [
                    if (tops.isEmpty)
                      SurfaceCard(
                        child: EmptyState(
                          icon: Icons.category_outlined,
                          title: l10n.t('category_empty'),
                          action: FilledButton(
                            onPressed: () => _openDialog(context),
                            child: Text(l10n.t('category_add')),
                          ),
                        ),
                      )
                    else
                      for (final top in tops) ...[
                        _topCategoryCard(context, store, l10n, top),
                        const SizedBox(height: 10),
                      ],
                    const SizedBox(height: 6),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => _openDialog(context),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text(l10n.t('category_add')),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      l10n.t('category_delete_msg'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 10.5,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.38,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topCategoryCard(
    BuildContext context,
    AppStore store,
    L10n l10n,
    Category top,
  ) {
    final theme = Theme.of(context);
    final children = store.childCategories(top.id);
    final count = store
        .queryTxns(ledgerId: store.activeLedgerId, categoryId: top.id)
        .length;

    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 6, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CategoryAvatar(category: top, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.categoryName(top),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${l10n.t('settings_record_count', {'n': '$count'})} · '
                      '${l10n.t('category_sub')} ${children.length}',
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
              PopupMenuButton<String>(
                iconSize: 18,
                icon: Icon(
                  Icons.more_vert_rounded,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
                ),
                onSelected: (value) async {
                  if (value == 'edit') {
                    await _openDialog(context, category: top);
                  } else if (value == 'addChild') {
                    await _openDialog(
                      context,
                      parentId: top.id,
                      type: top.type,
                    );
                  } else {
                    await _confirmDelete(context, store, l10n, top);
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'edit',
                    child: Text(l10n.t('action_edit')),
                  ),
                  PopupMenuItem(
                    value: 'addChild',
                    child: Text(l10n.t('category_sub')),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      l10n.t('action_delete'),
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                ],
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 52, top: 8, right: 10),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final child in children)
                  _childChip(
                    context,
                    l10n,
                    child,
                    () => _openDialog(context, category: child),
                  ),
                _childChip(
                  context,
                  l10n,
                  null,
                  () => _openDialog(context, parentId: top.id, type: top.type),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _childChip(
    BuildContext context,
    L10n l10n,
    Category? category,
    VoidCallback onTap,
  ) {
    final theme = Theme.of(context);
    final color = category == null
        ? theme.colorScheme.primary
        : colorOf(category.colorValue);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              category == null ? Icons.add_rounded : iconFor(category.iconKey),
              size: 12,
              color: color,
            ),
            const SizedBox(width: 4),
            Text(
              category == null
                  ? l10n.t('action_add')
                  : l10n.categoryName(category),
              style: TextStyle(
                fontSize: 11,
                color: color,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    AppStore store,
    L10n l10n,
    Category category,
  ) async {
    final ok = await showConfirmDialog(
      context,
      title: l10n.t('action_delete'),
      message: l10n.t('category_delete_msg'),
    );
    if (!ok) return;
    await store.deleteCategory(category.id);
  }

  Future<void> _openDialog(
    BuildContext context, {
    Category? category,
    String? parentId,
    TxnType? type,
  }) async {
    await showDialog<bool>(
      context: context,
      builder: (_) => _CategoryDialog(
        category: category,
        initialParentId: parentId,
        initialType: type ?? _type,
      ),
    );
  }
}

class _CategoryDialog extends StatefulWidget {
  final Category? category;
  final String? initialParentId;
  final TxnType initialType;

  const _CategoryDialog({
    this.category,
    this.initialParentId,
    required this.initialType,
  });

  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  late TextEditingController _name;
  late TxnType _type;
  late String _parentKey;
  late String _iconKey;
  late int _color;
  bool _nameReady = false;

  @override
  void initState() {
    super.initState();
    _type = widget.category?.type ?? widget.initialType;
    _parentKey = widget.category?.parentId ?? widget.initialParentId ?? '';
    _iconKey = widget.category?.iconKey ?? 'other';
    _color = widget.category?.colorValue ?? kColorPalette.first;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_nameReady) return;
    _nameReady = true;
    _name = TextEditingController(
      text: widget.category == null
          ? ''
          : L10n.of(context).categoryName(widget.category!),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final store = context.read<AppStore>();
    final l10n = L10n.of(context);
    final entered = _name.text.trim();
    if (entered.isEmpty) {
      showSnack(
        context,
        l10n.t('misc_input_required', {'field': l10n.t('label_name')}),
      );
      return;
    }
    final parentId = _parentKey.isEmpty ? null : _parentKey;
    if (widget.category == null) {
      await store.addCategory(
        Category(
          id: newId('cat_'),
          parentId: parentId,
          name: entered,
          type: _type,
          iconKey: _iconKey,
          colorValue: _color,
        ),
      );
    } else {
      final existing = widget.category!;
      final previousLabel = l10n.categoryName(existing);
      existing
        ..parentId = parentId
        ..type = _type
        ..iconKey = _iconKey
        ..colorValue = _color;
      if (entered != previousLabel) {
        existing
          ..name = entered
          ..nameKey = null;
      }
      await store.updateCategory(existing);
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _delete() async {
    final store = context.read<AppStore>();
    final l10n = L10n.of(context);
    final ok = await showConfirmDialog(
      context,
      title: l10n.t('action_delete'),
      message: l10n.t('category_delete_msg'),
    );
    if (!ok) return;
    await store.deleteCategory(widget.category!.id);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final store = context.watch<AppStore>();
    final theme = Theme.of(context);
    final exclude = widget.category == null
        ? <String>{}
        : store.categorySubtreeIds(widget.category!.id);
    final parents = store
        .topCategories(_type)
        .where((c) => !exclude.contains(c.id))
        .toList();

    return AlertDialog(
      title: Row(
        children: [
          Expanded(
            child: Text(
              l10n.t(
                widget.category == null ? 'category_add' : 'category_edit',
              ),
            ),
          ),
          if (widget.category != null)
            IconButton(
              tooltip: l10n.t('action_delete'),
              onPressed: _delete,
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 20,
                color: theme.colorScheme.error,
              ),
            ),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _name,
                autofocus: widget.category == null,
                decoration: InputDecoration(
                  labelText: l10n.t('label_name'),
                  hintText: l10n.t('category_name_hint'),
                ),
              ),
              const SizedBox(height: 12),
              SegmentedButton<TxnType>(
                segments: [
                  ButtonSegment(
                    value: TxnType.expense,
                    label: Text(l10n.t('category_expense')),
                  ),
                  ButtonSegment(
                    value: TxnType.income,
                    label: Text(l10n.t('category_income')),
                  ),
                ],
                selected: {_type},
                onSelectionChanged: (s) => setState(() {
                  _type = s.first;
                  _parentKey = '';
                }),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _parentKey,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: l10n.t('category_parent'),
                ),
                items: [
                  DropdownMenuItem(
                    value: '',
                    child: Text(l10n.t('category_top')),
                  ),
                  for (final parent in parents)
                    DropdownMenuItem(
                      value: parent.id,
                      child: Text(l10n.categoryName(parent)),
                    ),
                ],
                onChanged: (v) => setState(() => _parentKey = v ?? ''),
              ),
              const SizedBox(height: 16),
              Text(l10n.t('label_icon'), style: theme.textTheme.labelMedium),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 150),
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final key in kIconPickerKeys)
                        InkWell(
                          borderRadius: BorderRadius.circular(9),
                          onTap: () => setState(() => _iconKey = key),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: _iconKey == key
                                  ? colorOf(_color).withValues(alpha: 0.15)
                                  : theme.colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(
                                color: _iconKey == key
                                    ? colorOf(_color)
                                    : Colors.transparent,
                              ),
                            ),
                            child: Icon(iconFor(key), size: 17),
                          ),
                        ),
                    ],
                  ),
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
