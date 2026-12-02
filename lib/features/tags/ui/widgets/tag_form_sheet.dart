import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kuanto_app/core/utils/formatters.dart';
import 'package:kuanto_app/features/categories/utils/category_icons.dart';
import 'package:kuanto_app/features/tags/models/tag_models.dart';
import 'package:kuanto_app/features/tags/provider/tags_provider.dart';
import 'package:kuanto_app/features/tags/utils/tag_icons.dart';

/// Abre o modal de criação/edição de tag, centro de custo ou viagem.
///
/// Retorna a [TagModel] criada/atualizada, ou `null` se o utilizador cancelar.
Future<TagModel?> showTagFormSheet(
  BuildContext context,
  WidgetRef ref, {
  TagModel? tag,
}) {
  return showModalBottomSheet<TagModel>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _TagFormSheet(initial: tag),
  );
}

class _TagFormSheet extends ConsumerStatefulWidget {
  const _TagFormSheet({this.initial});

  final TagModel? initial;

  @override
  ConsumerState<_TagFormSheet> createState() => _TagFormSheetState();
}

class _TagFormSheetState extends ConsumerState<_TagFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;

  late String _kind;
  late int _color;
  late String _icon;
  DateTime? _startDate;
  DateTime? _endDate;
  bool _saving = false;

  bool get _isEditing => widget.initial != null;

  @override
  void initState() {
    super.initState();
    final tag = widget.initial;
    _nameController = TextEditingController(text: tag?.name ?? '');
    _kind = tag?.kind ?? 'tag';
    _color = tag?.color ?? const Color(0xFF2D9CDB).value;
    _icon = tag?.icon ?? 'sell';
    _startDate = tag?.startDate;
    _endDate = tag?.endDate;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool isStart}) async {
    final now = DateTime.now();
    final initial =
        isStart ? (_startDate ?? now) : (_endDate ?? _startDate ?? now);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
        if (_endDate != null && _endDate!.isBefore(picked)) {
          _endDate = picked;
        }
      } else {
        _endDate = picked;
      }
    });
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (_startDate != null &&
        _endDate != null &&
        _endDate!.isBefore(_startDate!)) {
      _showError('A data final deve ser depois da inicial.');
      return;
    }

    final name = _nameController.text.trim();
    if (name.isEmpty) return;

    setState(() => _saving = true);
    final notifier = ref.read(tagsProvider.notifier);

    try {
      final TagModel result;
      if (_isEditing) {
        result = widget.initial!.copyWith(
          name: name,
          kind: _kind,
          color: _color,
          icon: _icon,
          startDate: _startDate,
          endDate: _endDate,
        );
        await notifier.update(result);
      } else {
        result = await notifier.create(
          name: name,
          kind: _kind,
          color: _color,
          icon: _icon,
          startDate: _startDate,
          endDate: _endDate,
        );
      }
      ref.invalidate(tagSummariesProvider);
      ref.invalidate(tagSummariesIncludingArchivedProvider);
      if (mounted) Navigator.of(context).pop(result);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        _showError('Não foi possível salvar: $e');
      }
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _isEditing ? 'Editar tag' : 'Nova tag',
                style: theme.textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _nameController,
                autofocus: !_isEditing,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Nome',
                  hintText: 'Ex: Viagem Floripa',
                  prefixIcon: Icon(Icons.label_outline),
                ),
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? 'Informe o nome'
                    : null,
              ),
              const SizedBox(height: 18),
              Text('Tipo', style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: 'tag',
                    label: Text('Tag'),
                  ),
                  ButtonSegment(
                    value: 'cost_center',
                    label: Text('Centro de custo'),
                  ),
                  ButtonSegment(
                    value: 'trip',
                    label: Text('Viagem'),
                  ),
                ],
                selected: {_kind},
                onSelectionChanged: (selection) {
                  setState(() => _kind = selection.first);
                },
              ),
              const SizedBox(height: 18),
              Text('Cor', style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: kCategoryColors.map((color) {
                  final selected = color == _color;
                  return GestureDetector(
                    onTap: () => setState(() => _color = color),
                    child: CircleAvatar(
                      radius: 18,
                      backgroundColor: Color(color),
                      child: selected
                          ? const Icon(Icons.check,
                              color: Colors.white, size: 20)
                          : null,
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),
              Text('Ícone', style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: kTagIcons.map((icon) {
                  final selected = icon == _icon;
                  return GestureDetector(
                    onTap: () => setState(() => _icon = icon),
                    child: CircleAvatar(
                      radius: 20,
                      backgroundColor: selected
                          ? Color(_color).withOpacity(0.25)
                          : theme.colorScheme.surfaceContainerHighest,
                      child: Icon(
                        tagIcon(icon),
                        color: selected
                            ? Color(_color)
                            : theme.colorScheme.onSurface,
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),
              Text(
                'Período (opcional)',
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _PeriodField(
                      label: 'Início',
                      date: _startDate,
                      onTap: () => _pickDate(isStart: true),
                      onClear: _startDate == null
                          ? null
                          : () => setState(() => _startDate = null),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _PeriodField(
                      label: 'Fim',
                      date: _endDate,
                      onTap: () => _pickDate(isStart: false),
                      onClear: _endDate == null
                          ? null
                          : () => setState(() => _endDate = null),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check),
                label: Text(_isEditing ? 'Salvar alterações' : 'Criar tag'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PeriodField extends StatelessWidget {
  const _PeriodField({
    required this.label,
    required this.date,
    required this.onTap,
    this.onClear,
  });

  final String label;
  final DateTime? date;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: onClear == null
              ? const Icon(Icons.calendar_today_outlined, size: 18)
              : IconButton(
                  icon: const Icon(Icons.clear, size: 18),
                  onPressed: onClear,
                  tooltip: 'Limpar',
                ),
        ),
        child: Text(
          date == null ? 'Sem data' : DateFormatter.formatDayMonthYear(date!),
          style: TextStyle(
            color: date == null
                ? Theme.of(context).colorScheme.onSurfaceVariant
                : null,
          ),
        ),
      ),
    );
  }
}
