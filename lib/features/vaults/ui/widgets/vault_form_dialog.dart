import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:kuanto_app/features/vaults/models/vault_models.dart';

const List<int> kVaultColorOptions = [
  0xFF2D9CDB, // Azul
  0xFF27AE60, // Verde
  0xFF9B51E0, // Roxo
  0xFFF2994A, // Laranja
  0xFFEB5757, // Vermelho
  0xFF16A085, // Turquesa
];

const Map<String, IconData> kVaultIcons = {
  'savings': Icons.savings_outlined,
  'flight': Icons.flight_takeoff,
  'home': Icons.home_outlined,
  'directions_car': Icons.directions_car_outlined,
  'favorite': Icons.favorite_outline,
  'shield': Icons.shield_outlined,
  'shopping_bag': Icons.shopping_bag_outlined,
  'school': Icons.school_outlined,
};

IconData vaultIconData(String key) => kVaultIcons[key] ?? Icons.savings_outlined;

class VaultFormResult {
  const VaultFormResult({
    required this.name,
    this.description,
    required this.periodType,
    this.targetAmount,
    this.monthlyTarget,
    required this.color,
    required this.icon,
    required this.isShared,
  });

  final String name;
  final String? description;
  final VaultPeriodType periodType;
  final double? targetAmount;
  final double? monthlyTarget;
  final int color;
  final String icon;
  final bool isShared;
}

Future<VaultFormResult?> showVaultFormDialog(
  BuildContext context, {
  Vault? initial,
  bool hasPartner = true,
}) {
  return showModalBottomSheet<VaultFormResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _VaultFormSheet(
      initial: initial,
      hasPartner: hasPartner,
    ),
  );
}

class _VaultFormSheet extends StatefulWidget {
  const _VaultFormSheet({this.initial, required this.hasPartner});

  final Vault? initial;
  final bool hasPartner;

  @override
  State<_VaultFormSheet> createState() => _VaultFormSheetState();
}

class _VaultFormSheetState extends State<_VaultFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _descController;
  late final TextEditingController _targetController;
  late final TextEditingController _monthlyController;

  late VaultPeriodType _periodType;
  late int _color;
  late String _icon;
  late bool _isShared;

  @override
  void initState() {
    super.initState();
    final v = widget.initial;
    _nameController = TextEditingController(text: v?.name ?? '');
    _descController = TextEditingController(text: v?.description ?? '');
    _targetController = TextEditingController(
      text: v?.targetAmount != null
          ? v!.targetAmount!.toStringAsFixed(2).replaceAll('.', ',')
          : '',
    );
    _monthlyController = TextEditingController(
      text: v?.monthlyTarget != null
          ? v!.monthlyTarget!.toStringAsFixed(2).replaceAll('.', ',')
          : '',
    );
    _periodType = v?.periodType ?? VaultPeriodType.monthly;
    _color = v?.color ?? kVaultColorOptions.first;
    _icon = v?.icon ?? 'savings';
    _isShared = v?.isShared ?? widget.hasPartner;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _targetController.dispose();
    _monthlyController.dispose();
    super.dispose();
  }

  double? _parseMoney(String raw) {
    final cleaned = raw.trim().replaceAll('.', '').replaceAll(',', '.');
    if (cleaned.isEmpty) return null;
    return double.tryParse(cleaned);
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(
      VaultFormResult(
        name: _nameController.text.trim(),
        description: _descController.text.trim().isEmpty
            ? null
            : _descController.text.trim(),
        periodType: _periodType,
        targetAmount: _parseMoney(_targetController.text),
        monthlyTarget: _parseMoney(_monthlyController.text),
        color: _color,
        icon: _icon,
        isShared: _isShared,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.initial != null;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isEditing ? 'Editar cofre' : 'Novo cofre',
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _nameController,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Nome do cofre',
                  hintText: 'Ex.: Economia mensal, Viagem, Reserva',
                  border: OutlineInputBorder(),
                ),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Informe o nome do cofre'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descController,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Descrição (opcional)',
                  hintText: 'Objetivo ou combinado do casal',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<VaultPeriodType>(
                value: _periodType,
                decoration: const InputDecoration(
                  labelText: 'Período / formato',
                  border: OutlineInputBorder(),
                ),
                items: VaultPeriodType.values
                    .map(
                      (p) => DropdownMenuItem(
                        value: p,
                        child: Text(p.label),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _periodType = v);
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _targetController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Meta total (R\$)',
                        hintText: 'Ex.: 10000,00',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _monthlyController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Meta/mês (opcional)',
                        hintText: 'Ex.: 800,00',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              if (!isEditing && widget.hasPartner) ...[
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Compartilhar com parceiro(a)'),
                  subtitle: const Text(
                    'Ambos podem lançar valores e ver o progresso juntos',
                  ),
                  value: _isShared,
                  onChanged: (v) => setState(() => _isShared = v),
                ),
              ],
              const SizedBox(height: 12),
              Text('Cor', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                children: [
                  for (final c in kVaultColorOptions)
                    GestureDetector(
                      onTap: () => setState(() => _color = c),
                      child: CircleAvatar(
                        radius: 16,
                        backgroundColor: Color(c),
                        child: _color == c
                            ? const Icon(Icons.check,
                                size: 18, color: Colors.white)
                            : null,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text('Ícone', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final entry in kVaultIcons.entries)
                    ChoiceChip(
                      label: Icon(entry.value, size: 20),
                      selected: _icon == entry.key,
                      onSelected: (_) => setState(() => _icon = entry.key),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _submit,
                child: Text(isEditing ? 'Salvar alterações' : 'Criar cofre'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class VaultEntryFormResult {
  const VaultEntryFormResult({
    required this.amount,
    required this.entryType,
    this.note,
  });

  final double amount;
  final String entryType;
  final String? note;
}

Future<VaultEntryFormResult?> showVaultEntryDialog(
  BuildContext context, {
  String initialType = 'deposit',
}) {
  return showModalBottomSheet<VaultEntryFormResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _VaultEntrySheet(initialType: initialType),
  );
}

class _VaultEntrySheet extends StatefulWidget {
  const _VaultEntrySheet({required this.initialType});

  final String initialType;

  @override
  State<_VaultEntrySheet> createState() => _VaultEntrySheetState();
}

class _VaultEntrySheetState extends State<_VaultEntrySheet> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  late String _entryType;

  @override
  void initState() {
    super.initState();
    _entryType = widget.initialType;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final raw =
        _amountController.text.trim().replaceAll('.', '').replaceAll(',', '.');
    final value = double.tryParse(raw);
    if (value == null || value <= 0) return;
    Navigator.of(context).pop(
      VaultEntryFormResult(
        amount: value,
        entryType: _entryType,
        note: _noteController.text.trim().isEmpty
            ? null
            : _noteController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final isDeposit = _entryType == 'deposit';

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottomInset),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              isDeposit ? 'Guardar no cofre' : 'Retirar do cofre',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'deposit',
                  icon: Icon(Icons.add_circle_outline),
                  label: Text('Guardar'),
                ),
                ButtonSegment(
                  value: 'withdrawal',
                  icon: Icon(Icons.remove_circle_outline),
                  label: Text('Retirar'),
                ),
              ],
              selected: {_entryType},
              onSelectionChanged: (s) => setState(() => _entryType = s.first),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _amountController,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: const InputDecoration(
                labelText: 'Valor (R\$)',
                hintText: 'Ex.: 250,00',
                prefixText: 'R\$ ',
                border: OutlineInputBorder(),
              ),
              validator: (v) {
                final cleaned =
                    (v ?? '').trim().replaceAll('.', '').replaceAll(',', '.');
                final parsed = double.tryParse(cleaned);
                if (parsed == null || parsed <= 0) {
                  return 'Informe um valor maior que zero';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _noteController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Observação (opcional)',
                hintText: 'Ex.: Economia do salário',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _submit,
              icon: Icon(isDeposit ? Icons.savings : Icons.outbox_outlined),
              label: Text(isDeposit ? 'Confirmar aporte' : 'Confirmar retirada'),
            ),
          ],
        ),
      ),
    );
  }
}
