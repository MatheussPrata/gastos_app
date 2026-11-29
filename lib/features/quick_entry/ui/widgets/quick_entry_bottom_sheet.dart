import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import 'package:gastos_app/core/router/app_router.dart';
import 'package:gastos_app/core/theme/app_theme.dart';
import 'package:gastos_app/core/utils/formatters.dart';
import 'package:gastos_app/features/auth/provider/auth_provider.dart';
import 'package:gastos_app/features/categories/models/category_models.dart'
    as cat;
import 'package:gastos_app/features/categories/provider/categories_provider.dart';
import 'package:gastos_app/features/credit_cards/models/credit_card_model.dart';
import 'package:gastos_app/features/credit_cards/provider/credit_cards_provider.dart';
import 'package:gastos_app/features/planning/models/planning_models.dart';
import 'package:gastos_app/features/planning/provider/planning_provider.dart';
import 'package:gastos_app/features/planning/repository/planning_repository.dart';
import 'package:gastos_app/features/quick_entry/models/parsed_quick_entry.dart';
import 'package:gastos_app/features/quick_entry/services/natural_language_parser.dart';
import 'package:gastos_app/features/quick_entry/services/voice_input_service.dart';
import 'package:gastos_app/features/recurring/provider/recurring_provider.dart';
import 'package:gastos_app/features/transactions/models/transaction_models.dart';
import 'package:gastos_app/features/transactions/provider/transactions_provider.dart';

/// BottomSheet de lançamento rápido por texto natural ou voz.
class QuickEntryBottomSheet extends ConsumerStatefulWidget {
  /// Cria o bottom sheet de lançamento rápido.
  const QuickEntryBottomSheet({super.key});

  @override
  ConsumerState<QuickEntryBottomSheet> createState() =>
      _QuickEntryBottomSheetState();
}

class _QuickEntryBottomSheetState extends ConsumerState<QuickEntryBottomSheet> {
  final _textController = TextEditingController();
  final _focusNode = FocusNode();
  final _voiceService = VoiceInputService();
  late NaturalLanguageParser _parser;
  ParsedQuickEntry _parsed = _emptyEntry();
  StreamSubscription<VoiceInputEvent>? _voiceSubscription;
  bool _isListening = false;
  bool _isSaving = false;
  String? _voiceStatus;

  @override
  void initState() {
    super.initState();
    _parser = NaturalLanguageParser();
    _textController.addListener(_onTextChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusNode.requestFocus();
      unawaited(_reparse());
    });
  }

  @override
  void dispose() {
    unawaited(_voiceSubscription?.cancel() ?? Future<void>.value());
    unawaited(_voiceService.cancel());
    _textController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    unawaited(_reparse());
  }

  Future<void> _reparse() async {
    final cards = ref.read(creditCardsProvider).valueOrNull ?? const [];
    final categories = ref.read(categoriesListProvider).valueOrNull ?? const [];
    final history = ref.read(transactionsListProvider).valueOrNull ?? const [];
    final parsed = _parser.parse(
      _textController.text,
      cards: cards,
      categories: categories,
      history: history,
    );
    setState(() => _parsed = parsed);
  }

  static ParsedQuickEntry _emptyEntry() => ParsedQuickEntry(
        amount: 0,
        description: '',
        isExpense: true,
        date: DateTime.now(),
        paymentMethod: PaymentMethods.money,
        rawText: '',
        confidence: 0,
      );

  Future<void> _toggleVoice() async {
    if (_isListening) {
      await _voiceService.stopListening();
      setState(() {
        _isListening = false;
        _voiceStatus = null;
      });
      return;
    }

    final available = await _voiceService.isAvailable();
    if (!available) {
      _showError('Reconhecimento de voz não disponível neste dispositivo.');
      return;
    }

    await _voiceSubscription?.cancel();
    _voiceSubscription = _voiceService.events.listen(_onVoiceEvent);

    final started = await _voiceService.startListening();
    if (started['started'] == true) {
      setState(() {
        _isListening = true;
        _voiceStatus = 'Ouvindo…';
      });
    } else if (started['waitingPermission'] == true) {
      setState(() => _voiceStatus = 'Aguardando permissão do microfone…');
    }
  }

  void _onVoiceEvent(VoiceInputEvent event) {
    switch (event) {
      case VoiceStartedEvent():
        setState(() => _voiceStatus = 'Ouvindo…');
      case VoicePartialEvent(:final text):
        if (text.isNotEmpty) {
          _textController.text = text;
          _textController.selection = TextSelection.collapsed(
            offset: _textController.text.length,
          );
        }
      case VoiceResultEvent(:final alternatives):
        if (alternatives.isNotEmpty) {
          _textController.text = alternatives.first;
          _textController.selection = TextSelection.collapsed(
            offset: _textController.text.length,
          );
        }
        setState(() {
          _isListening = false;
          _voiceStatus = null;
        });
      case VoiceErrorEvent(:final error):
        setState(() {
          _isListening = false;
          _voiceStatus = null;
        });
        _showError('Erro no reconhecimento: $error');
      case VoicePermissionEvent(:final granted):
        if (granted) {
          unawaited(_toggleVoice());
        } else {
          setState(() {
            _isListening = false;
            _voiceStatus = null;
          });
          _showError('Permissão de microfone negada.');
        }
      default:
        break;
    }
  }

  Future<void> _save() async {
    if (_parsed.amount <= 0 || _parsed.description.isEmpty) {
      _showError('Informe uma descrição e um valor maior que zero.');
      return;
    }

    setState(() => _isSaving = true);

    try {
      final userId = ref.read(currentUserProvider)?.id ?? 'guest';
      final now = DateTime.now();
      final repository = ref.read(transactionsRepositoryProvider);

      final transaction = Transaction(
        id: const Uuid().v4(),
        userId: userId,
        amount: _parsed.amount,
        description: _parsed.description,
        date: _parsed.date,
        categoryId: _parsed.suggestedCategoryId,
        creditCardId: _parsed.paymentMethod == PaymentMethods.creditCard
            ? _parsed.matchedCardId
            : null,
        paymentMethod: _parsed.paymentMethod,
        isExpense: _parsed.isExpense,
        createdAt: now,
        updatedAt: now,
      );

      await repository.createTransaction(transaction);

      ref
        ..invalidate(monthTransactionsProvider)
        ..invalidate(transactionsListProvider)
        ..invalidate(monthlyStatsProvider)
        ..invalidate(recentMonthlyStatsProvider)
        ..invalidate(recurringListProvider)
        ..invalidate(monthPlanningProvider)
        ..invalidate(planningProgressProvider)
        ..invalidate(planningAlertsProvider)
        ..invalidate(unreadAlertsProvider)
        ..invalidate(monthlyIncomeProvider)
        ..invalidate(incomeAttributionProvider)
        ..invalidate(monthSpentTotalProvider)
        ..invalidate(cardsWithSpentProvider)
        ..invalidate(cardCategorySpendingProvider)
        ..invalidate(cardForecastProvider);

      for (final scope in BudgetScope.values) {
        ref.read(planningRepositoryProvider).checkAndCreateAlertsInBackground(
              month: _parsed.date,
              scope: scope,
            );
      }

      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) _showError('Erro ao salvar: $e');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _openDetails() {
    if (_parsed.amount <= 0 || _parsed.description.isEmpty) {
      _showError('Informe uma descrição e um valor para abrir os detalhes.');
      return;
    }
    Navigator.of(context).pop();
    unawaited(
      context.push(
        RouteNames.transactionForm,
        extra: {
          'isEditing': false,
          'isExpense': _parsed.isExpense,
          'description': _parsed.description,
          'amount': _parsed.amount,
          'date': _parsed.date,
          'categoryId': _parsed.suggestedCategoryId,
          'paymentMethod': _parsed.paymentMethod,
          'creditCardId': _parsed.matchedCardId,
        },
      ),
    );
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _parsed.date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() => _parsed = _parsed.copyWith(date: picked));
    }
  }

  Future<void> _pickCategory(List<cat.Category> categories) async {
    final eligible = categories
        .where((c) => c.isExpenseDefault == _parsed.isExpense)
        .toList();
    final selected = await showModalBottomSheet<String?>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Selecionar categoria',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  ListTile(
                    leading: const Icon(Icons.block),
                    title: const Text('Nenhuma'),
                    onTap: () => Navigator.pop(ctx, null),
                  ),
                  for (final category in eligible)
                    ListTile(
                      title: Text(category.name),
                      onTap: () => Navigator.pop(ctx, category.id),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (selected == null) {
      setState(
        () => _parsed = _parsed.copyWith(
          suggestedCategoryId: null,
          suggestedCategoryName: null,
        ),
      );
    } else {
      final category = eligible.firstWhere((c) => c.id == selected);
      setState(
        () => _parsed = _parsed.copyWith(
          suggestedCategoryId: category.id,
          suggestedCategoryName: category.name,
        ),
      );
    }
  }

  Future<void> _pickPaymentMethod(List<CreditCardItem> cards) async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Forma de pagamento',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final method in PaymentMethods.all)
                    ListTile(
                      title: Text(method),
                      onTap: () => Navigator.pop(ctx, method),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (selected == null) return;
    setState(
      () => _parsed = _parsed.copyWith(
        paymentMethod: selected,
        matchedCardId: selected == PaymentMethods.creditCard
            ? _parsed.matchedCardId
            : null,
        matchedCardName: selected == PaymentMethods.creditCard
            ? _parsed.matchedCardName
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(categoriesListProvider);
    final cardsAsync = ref.watch(creditCardsProvider);
    ref.watch(transactionsListProvider);

    // Reanalisa o texto quando categorias/cartões terminam de carregar,
    // caso o usuário já tenha digitado algo antes dos dados chegarem.
    ref.listen(categoriesListProvider, (_, __) {
      if (_textController.text.isNotEmpty) {
        unawaited(_reparse());
      }
    });
    ref.listen(creditCardsProvider, (_, __) {
      if (_textController.text.isNotEmpty) {
        unawaited(_reparse());
      }
    });

    final categories = categoriesAsync.valueOrNull ?? const <cat.Category>[];
    final cards = cardsAsync.valueOrNull ?? const <CreditCardItem>[];

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHandle(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Text(
                'Lançamento rápido',
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _textController,
                focusNode: _focusNode,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: 'Ex: Almoço 38,50 no Nubank',
                  prefixIcon: const Icon(Icons.short_text),
                  suffixIcon: _buildMicButton(),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            if (_voiceStatus != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Center(
                  child: Text(
                    _voiceStatus!,
                    style: TextStyle(
                      color: AppColors.primary,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            _buildPreview(categories, cards),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _isSaving ? null : _openDetails,
                      child: const Text('Detalhes'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _isSaving ? null : _save,
                      child: _isSaving
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Salvar'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHandle() {
    return Center(
      child: Container(
        margin: const EdgeInsets.only(top: 8),
        width: 40,
        height: 4,
        decoration: BoxDecoration(
          color: Colors.grey.shade400,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }

  Widget _buildMicButton() {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      child: IconButton(
        icon: Icon(
          _isListening ? Icons.mic : Icons.mic_none,
          color: _isListening ? AppColors.expense : null,
        ),
        tooltip: _isListening ? 'Parar de ouvir' : 'Falar',
        onPressed: _toggleVoice,
      ),
    );
  }

  Widget _buildPreview(
    List<cat.Category> categories,
    List<CreditCardItem> cards,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.center,
        children: [
          _buildTypeChip(),
          _buildDateChip(),
          _buildCategoryChip(categories),
          _buildPaymentChip(cards),
          if (_parsed.amount > 0)
            Chip(
              avatar: Icon(
                _parsed.isExpense ? Icons.arrow_downward : Icons.arrow_upward,
                size: 16,
                color: _parsed.isExpense ? AppColors.expense : AppColors.income,
              ),
              label: Text(CurrencyFormatter.format(_parsed.amount)),
            ),
        ],
      ),
    );
  }

  Widget _buildTypeChip() {
    return ActionChip(
      avatar: Icon(
        _parsed.isExpense ? Icons.arrow_downward : Icons.arrow_upward,
        size: 16,
        color: _parsed.isExpense ? AppColors.expense : AppColors.income,
      ),
      label: Text(_parsed.isExpense ? 'Despesa' : 'Receita'),
      onPressed: () {
        setState(
          () => _parsed = _parsed.copyWith(
            isExpense: !_parsed.isExpense,
            suggestedCategoryId: null,
            suggestedCategoryName: null,
          ),
        );
      },
    );
  }

  Widget _buildDateChip() {
    return ActionChip(
      avatar: const Icon(Icons.calendar_today, size: 16),
      label: Text(DateFormatter.formatDayMonthYear(_parsed.date)),
      onPressed: _pickDate,
    );
  }

  Widget _buildCategoryChip(List<cat.Category> categories) {
    final label = _parsed.suggestedCategoryName ??
        categories
            .firstWhere(
              (c) => c.id == _parsed.suggestedCategoryId,
              orElse: () => const cat.Category(
                id: '',
                name: 'Sem categoria',
                color: 0xFFB8B8B8,
                icon: 'category',
              ),
            )
            .name;
    return ActionChip(
      avatar: const Icon(Icons.category, size: 16),
      label: Text(label),
      onPressed: () async => _pickCategory(categories),
    );
  }

  Widget _buildPaymentChip(List<CreditCardItem> cards) {
    var label = _parsed.paymentMethod;
    if (_parsed.matchedCardName != null &&
        _parsed.paymentMethod == PaymentMethods.creditCard) {
      label = '${_parsed.paymentMethod} • ${_parsed.matchedCardName}';
    }
    return ActionChip(
      avatar: const Icon(Icons.payment, size: 16),
      label: Text(label),
      onPressed: () async => _pickPaymentMethod(cards),
    );
  }
}

/// Exibe o [QuickEntryBottomSheet] como um modal bottom sheet.
Future<bool?> showQuickEntryBottomSheet(BuildContext context) async {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => const QuickEntryBottomSheet(),
  );
}
