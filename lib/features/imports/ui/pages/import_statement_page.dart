import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gastos_app/core/theme/app_theme.dart';
import 'package:gastos_app/core/utils/formatters.dart';
import 'package:gastos_app/features/auth/provider/auth_provider.dart';
import 'package:gastos_app/features/categories/models/category_models.dart' as cat;
import 'package:gastos_app/features/categories/provider/categories_provider.dart';
import 'package:gastos_app/features/credit_cards/models/credit_card_model.dart';
import 'package:gastos_app/features/credit_cards/provider/credit_cards_provider.dart';
import 'package:gastos_app/features/imports/models/import_models.dart';
import 'package:gastos_app/features/imports/services/statement_import_service.dart';
import 'package:gastos_app/features/transactions/models/transaction_models.dart';
import 'package:gastos_app/features/transactions/provider/transactions_provider.dart';

class ImportStatementPage extends ConsumerStatefulWidget {
  const ImportStatementPage({
    super.key,
    this.initialFilePath,
    this.initialFileName,
  });

  final String? initialFilePath;
  final String? initialFileName;

  @override
  ConsumerState<ImportStatementPage> createState() =>
      _ImportStatementPageState();
}

class _ImportStatementPageState extends ConsumerState<ImportStatementPage> {
  bool _parsing = false;
  bool _importing = false;
  StatementImportResult? _result;
  List<ImportedTransaction> _transactions = [];
  String? _defaultPaymentMethod;
  String? _defaultCreditCardId;

  @override
  void initState() {
    super.initState();
    // Ensure default categories are seeded before importing.
    Future(() => ref.read(categoriesListProvider.notifier).loadCategories());
    final initialPath = widget.initialFilePath;
    if (initialPath != null && initialPath.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _loadFromFilePath(
          initialPath,
          widget.initialFileName ?? initialPath.split('/').last,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(categoriesListProvider);
    final cardsAsync = ref.watch(creditCardsProvider);

    final selectedCount = _transactions.where((t) => t.selected).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Importar extrato'),
      ),
      body: _result == null
          ? _buildFileSelection()
          : _buildReview(
              categoriesAsync.value ?? const [],
              cardsAsync.value ?? const [],
            ),
      bottomNavigationBar: _result == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: ElevatedButton(
                  onPressed: _importing || selectedCount == 0 ? null : _import,
                  child: _importing
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text('Importar $selectedCount lançamento(s)'),
                ),
              ),
            ),
    );
  }

  Widget _buildFileSelection() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            elevation: 0,
            color: AppColors.primary.withAlpha(18),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: AppColors.primary.withAlpha(60)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const Icon(
                    Icons.upload_file,
                    size: 64,
                    color: AppColors.primary,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Importar extrato bancário ou fatura',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Selecione um arquivo .ofx, .csv ou .pdf (fatura de cartão) '
                    'gerado pelo seu banco (Mercado Pago, Nubank, Inter, Itaú, '
                    'Bradesco, Santander, Banco do Brasil).',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    onPressed: _parsing ? null : _pickFile,
                    icon: _parsing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.folder_open),
                    label: Text(_parsing ? 'Lendo...' : 'Escolher arquivo'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          _buildTips(),
        ],
      ),
    );
  }

  Widget _buildTips() {
    return Card(
      elevation: 0,
      color: Colors.grey.shade100,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Dicas',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: Colors.grey.shade800,
              ),
            ),
            const SizedBox(height: 8),
            _tip('Parcelas como "Cama 4/12" são detectadas automaticamente.'),
            _tip('Transações duplicadas vêm desmarcadas por padrão.'),
            _tip('Escolha o cartão do lote para aplicar a todas as despesas.'),
          ],
        ),
      ),
    );
  }

  Widget _tip(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.check_circle, size: 14, color: AppColors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReview(
    List<cat.Category> categories,
    List<CreditCardItem> cards,
  ) {
    final summary = _buildSummary();

    return Column(
      children: [
        _buildSummaryHeader(summary),
        _buildBatchControls(categories, cards),
        if (_result!.warnings.isNotEmpty) _buildWarnings(),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
            itemCount: _transactions.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              return _ImportItemTile(
                transaction: _transactions[index],
                categories: categories,
                cards: cards,
                onChanged: (updated) {
                  setState(() => _transactions[index] = updated);
                },
              );
            },
          ),
        ),
      ],
    );
  }

  ImportSummary _buildSummary() {
    final total = _transactions.length;
    final duplicates = _transactions.where((t) => t.isDuplicate).length;
    final installments = _transactions.where((t) => _isInstallment(t)).length;
    final selected = _transactions.where((t) => t.selected).length;

    return ImportSummary(
      totalRead: total,
      newCount: selected,
      duplicateCount: duplicates,
      installmentCount: installments,
    );
  }

  Widget _buildSummaryHeader(ImportSummary summary) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _result!.fileName,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          if (_result!.detectedBank != null)
            Text(
              'Banco detectado: ${_result!.detectedBank}',
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              _summaryChip('Lidas', summary.totalRead, AppColors.primary),
              const SizedBox(width: 8),
              _summaryChip('Novas', summary.newCount, AppColors.income),
              const SizedBox(width: 8),
              _summaryChip(
                'Ignoradas',
                summary.duplicateCount,
                Colors.grey,
              ),
              const SizedBox(width: 8),
              _summaryChip(
                'Parceladas',
                summary.installmentCount,
                AppColors.expense,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _summaryChip(String label, int value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: color.withAlpha(20),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withAlpha(60)),
        ),
        child: Column(
          children: [
            Text(
              '$value',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: color,
              ),
            ),
            Text(
              label,
              style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBatchControls(
    List<cat.Category> categories,
    List<CreditCardItem> cards,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Card(
        elevation: 0,
        color: Colors.grey.shade100,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Padrão do lote',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                value: _defaultPaymentMethod,
                decoration: const InputDecoration(
                  labelText: 'Forma de pagamento',
                  isDense: true,
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Nenhuma'),
                  ),
                  for (final method in PaymentMethods.all)
                    DropdownMenuItem(value: method, child: Text(method)),
                ],
                onChanged: (value) {
                  setState(() => _defaultPaymentMethod = value);
                  _applyPaymentMethodToAll(value);
                },
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                value: _defaultCreditCardId,
                decoration: const InputDecoration(
                  labelText: 'Cartão de crédito padrão',
                  isDense: true,
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Nenhum'),
                  ),
                  for (final card in cards)
                    DropdownMenuItem(value: card.id, child: Text(card.name)),
                ],
                onChanged: (value) {
                  setState(() => _defaultCreditCardId = value);
                  _applyCreditCardToAll(value);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _applyPaymentMethodToAll(String? method) {
    if (method == null) return;
    setState(() {
      _transactions = _transactions
          .map(
            (t) => t.copyWith(
              paymentMethod: t.paymentMethod.isEmpty ? method : t.paymentMethod,
            ),
          )
          .toList();
    });
  }

  void _applyCreditCardToAll(String? cardId) {
    setState(() {
      _transactions = _transactions
          .map(
            (t) => t.copyWith(
              creditCardId: cardId,
              paymentMethod: t.paymentMethod.isEmpty && cardId != null
                  ? PaymentMethods.creditCard
                  : t.paymentMethod,
            ),
          )
          .toList();
    });
  }

  Widget _buildWarnings() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Card(
        elevation: 0,
        color: Colors.orange.withAlpha(24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: Colors.orange.withAlpha(80)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.warning_amber, size: 18, color: Colors.orange),
                  SizedBox(width: 8),
                  Text(
                    'Avisos',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              for (final warning in _result!.warnings.take(5))
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '• $warning',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _loadFromFilePath(String path, String name) async {
    setState(() => _parsing = true);
    try {
      final file = File(path);
      if (!await file.exists()) {
        _showError('Arquivo compartilhado não encontrado.');
        return;
      }
      final bytes = await file.readAsBytes();
      await _parseAndEnrich(bytes, name);
    } catch (e) {
      _showError('Erro ao ler arquivo: $e');
    } finally {
      if (mounted) setState(() => _parsing = false);
    }
  }

  Future<void> _parseAndEnrich(Uint8List bytes, String name) async {
    final service = ref.read(statementImportServiceProvider);
    final parsed = service.parseFile(bytes, name);

    final existing = await ref.read(transactionsListProvider.future);
    final categories = ref.read(categoriesListProvider).value ?? const [];
    final enriched = await service.enrich(
      parsed,
      existingTransactions: existing,
      categories: categories,
    );

    if (!mounted) return;
    setState(() {
      _result = enriched;
      _transactions = enriched.transactions;
    });
  }

  Future<void> _pickFile() async {
    setState(() => _parsing = true);
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['ofx', 'csv', 'pdf'],
        withData: true,
      );

      if (picked == null || picked.files.isEmpty) return;

      final file = picked.files.first;
      Uint8List? bytes = file.bytes;
      if (bytes == null && file.path != null) {
        bytes = await File(file.path!).readAsBytes();
      }
      final name = file.name;

      if (bytes == null) {
        _showError('Não foi possível ler o arquivo.');
        return;
      }

      await _parseAndEnrich(Uint8List.fromList(bytes), name);
    } catch (e) {
      _showError('Erro ao ler arquivo: $e');
    } finally {
      if (mounted) setState(() => _parsing = false);
    }
  }

  Future<void> _import() async {
    final selected = _transactions.where((t) => t.selected).toList();
    if (selected.isEmpty) {
      _showError('Nenhuma transação selecionada.');
      return;
    }

    setState(() => _importing = true);
    try {
      final service = ref.read(statementImportServiceProvider);
      final userId = ref.read(currentUserProvider)?.id ?? 'guest';

      final enriched = _result!.copyWith(transactions: selected);
      final count = await service.persist(
        enriched,
        userId: userId,
        defaultPaymentMethod: _defaultPaymentMethod,
        defaultCreditCardId: _defaultCreditCardId,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$count lançamento(s) importado(s).')),
        );
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      _showError('Erro ao importar: $e');
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  bool _isInstallment(ImportedTransaction t) =>
      t.currentInstallment != null &&
      t.totalInstallments != null &&
      t.totalInstallments! >= 2;
}

class _ImportItemTile extends StatelessWidget {
  const _ImportItemTile({
    required this.transaction,
    required this.categories,
    required this.cards,
    required this.onChanged,
  });

  final ImportedTransaction transaction;
  final List<cat.Category> categories;
  final List<CreditCardItem> cards;
  final ValueChanged<ImportedTransaction> onChanged;

  @override
  Widget build(BuildContext context) {
    final isInstallment = _isInstallment(transaction);
    final color = transaction.isExpense ? AppColors.expense : AppColors.income;

    return Opacity(
      opacity: transaction.isDuplicate ? 0.55 : 1.0,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Checkbox(
                  value: transaction.selected,
                  onChanged: transaction.isDuplicate
                      ? null
                      : (value) => onChanged(
                            transaction.copyWith(selected: value ?? false),
                          ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        transaction.description,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${DateFormatter.formatDayMonthYear(transaction.date)} • '
                        '${CurrencyFormatter.format(transaction.amount)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      if (transaction.isDuplicate &&
                          transaction.duplicateReason != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Row(
                            children: [
                              Icon(
                                Icons.copy,
                                size: 12,
                                color: Colors.grey.shade600,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  transaction.duplicateReason!,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (isInstallment) _buildInstallmentBadge(),
                    ],
                  ),
                ),
                Text(
                  CurrencyFormatter.format(transaction.amount),
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _buildCategoryDropdown(),
            if (transaction.isExpense) ...[
              const SizedBox(height: 8),
              _buildPaymentMethodDropdown(),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInstallmentBadge() {
    final current = transaction.currentInstallment!;
    final total = transaction.totalInstallments!;
    final expand = transaction.expandInstallments;

    String label;
    if (expand) {
      label = '$current/$total • Criará $total parcelas '
          '(1-$current pagas, ${current + 1}-$total futuras)';
    } else {
      label = '$current/$total • Importar apenas esta parcela';
    }

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.primary.withAlpha(24),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'Expandir',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
          ),
          Switch(
            value: expand,
            onChanged: (value) => onChanged(
              transaction.copyWith(expandInstallments: value),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryDropdown() {
    final filtered = categories
        .where((c) => c.isExpenseDefault == transaction.isExpense)
        .toList();

    final hasSelected = filtered.any((c) => c.id == transaction.selectedCategoryId);

    return DropdownButtonFormField<String?>(
      value: hasSelected ? transaction.selectedCategoryId : null,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Categoria',
        isDense: true,
      ),
      hint: const Text('Sem categoria'),
      items: [
        const DropdownMenuItem<String?>(value: null, child: Text('Sem categoria')),
        for (final category in filtered)
          DropdownMenuItem(value: category.id, child: Text(category.name)),
      ],
      onChanged: (value) => onChanged(
        transaction.copyWith(selectedCategoryId: value),
      ),
    );
  }

  Widget _buildPaymentMethodDropdown() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          value: transaction.paymentMethod.isEmpty
              ? PaymentMethods.all.first
              : transaction.paymentMethod,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Pagamento',
            isDense: true,
          ),
          items: [
            for (final method in PaymentMethods.all)
              DropdownMenuItem(value: method, child: Text(method)),
          ],
          onChanged: (value) => onChanged(
            transaction.copyWith(paymentMethod: value ?? transaction.paymentMethod),
          ),
        ),
        if (transaction.paymentMethod == PaymentMethods.creditCard)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: DropdownButtonFormField<String?>(
              value: transaction.creditCardId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Cartão',
                isDense: true,
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Selecione'),
                ),
                for (final card in cards)
                  DropdownMenuItem(value: card.id, child: Text(card.name)),
              ],
              onChanged: (value) => onChanged(
                transaction.copyWith(creditCardId: value),
              ),
            ),
          ),
      ],
    );
  }

  bool _isInstallment(ImportedTransaction t) =>
      t.currentInstallment != null &&
      t.totalInstallments != null &&
      t.totalInstallments! >= 2;
}
