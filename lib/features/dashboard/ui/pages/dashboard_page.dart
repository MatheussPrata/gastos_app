import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:kuanto_app/core/database/app_database.dart' as db;
import 'package:kuanto_app/core/notifications/notification_permission_service.dart';
import 'package:kuanto_app/core/notifications/notification_permissions_provider.dart';
import 'package:kuanto_app/core/router/app_router.dart';
import 'package:kuanto_app/core/theme/app_theme.dart';
import 'package:kuanto_app/core/utils/formatters.dart';
import 'package:kuanto_app/core/widgets/deferred.dart';
import 'package:kuanto_app/features/auth/provider/auth_provider.dart';
import 'package:kuanto_app/features/capture_notifications/provider/captured_transactions_provider.dart';
import 'package:kuanto_app/features/credit_cards/provider/credit_cards_provider.dart';
import 'package:kuanto_app/features/dashboard/data/dashboard_snapshot.dart';
import 'package:kuanto_app/features/dashboard/ui/widgets/balance_sparkline.dart';
import 'package:kuanto_app/features/dashboard/ui/widgets/monthly_forecast_card.dart';
import 'package:kuanto_app/features/dashboard/ui/widgets/settings_drawer.dart';
import 'package:kuanto_app/features/dashboard/ui/widgets/upcoming_bills.dart';
import 'package:kuanto_app/features/insights/provider/insights_provider.dart';
import 'package:kuanto_app/features/insights/provider/monthly_wrapped_provider.dart';
import 'package:kuanto_app/features/insights/ui/widgets/insights_card.dart';
import 'package:kuanto_app/features/insights/ui/widgets/monthly_wrapped_banner.dart';
import 'package:kuanto_app/features/planning/models/planning_models.dart';
import 'package:kuanto_app/features/planning/provider/planning_provider.dart';
import 'package:kuanto_app/features/planning/repository/planning_repository.dart';
import 'package:kuanto_app/features/quick_entry/ui/widgets/quick_entry_bottom_sheet.dart';
import 'package:kuanto_app/features/receipts/ui/receipt_navigation.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart';
import 'package:kuanto_app/features/transactions/provider/transactions_provider.dart';
import 'package:kuanto_app/features/transactions/services/transaction_reminder_service.dart';
import 'package:kuanto_app/features/transactions/ui/widgets/transaction_tile.dart';

const List<String> _monthNames = [
  'Janeiro',
  'Fevereiro',
  'Março',
  'Abril',
  'Maio',
  'Junho',
  'Julho',
  'Agosto',
  'Setembro',
  'Outubro',
  'Novembro',
  'Dezembro',
];

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final selectedMonth = ref.watch(selectedMonthProvider);
    final transactionsAsync = ref.watch(monthTransactionsProvider);
    final snapshot = ref.watch(dashboardSnapshotProvider).valueOrNull;
    final cachedSnapshot =
        snapshot != null && snapshot.monthKey == monthKeyOf(selectedMonth)
            ? snapshot.transactions
            : null;
    final transactions = transactionsAsync.valueOrNull ?? cachedSnapshot;

    ref.listen<AsyncValue<List<Transaction>>>(monthTransactionsProvider,
        (previous, next) {
      final list = next.valueOrNull;
      if (list != null) {
        unawaited(
          saveDashboardSnapshot(ref.read(selectedMonthProvider), list),
        );
      }
    });

    return Scaffold(
      drawer: const SettingsDrawer(),
      appBar: AppBar(
        leading: Builder(
          builder: (context) => IconButton(
            icon: SvgPicture.asset(
              'assets/images/kuanto_logo.svg',
              width: 28,
              height: 28,
            ),
            tooltip: 'Menu',
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
        ),
        title: Text('Olá, ${user?.username ?? 'Usuário'}'),
        actions: [
          const _CaptureReviewBadgeButton(),
          IconButton(
            icon: const Icon(Icons.bolt),
            tooltip: 'Lançamento rápido',
            onPressed: () => showQuickEntryBottomSheet(context),
          ),
          IconButton(
            icon: const Icon(Icons.qr_code_scanner),
            tooltip: 'Ler cupom fiscal',
            onPressed: () => context.push(RouteNames.receiptScanner),
          ),
        ],
      ),
      body: CustomScrollView(
        key: const PageStorageKey<String>('dashboard-scroll'),
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildMonthSelector(context, ref, selectedMonth),
                const Deferred(child: _NotificationBanner()),
                _buildSummary(
                  context,
                  transactionsAsync,
                  fallback: cachedSnapshot,
                ),
                const Deferred(child: MonthlyForecastCard()),
                const Deferred(child: MonthlyWrappedBanner()),
                const Deferred(child: InsightsCard()),
                const Deferred(child: UpcomingBills()),
              ],
            ),
          ),
          if (transactions != null && transactions.isNotEmpty)
            SliverToBoxAdapter(
              child: _buildTransactionsHeader(context, transactions.length),
            ),
          _buildTransactionsSliver(
            context,
            ref,
            transactionsAsync,
            fallback: cachedSnapshot,
          ),
          const SliverPadding(padding: EdgeInsets.only(bottom: 88)),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Nova transação',
        onPressed: () => context.push(
          RouteNames.transactionForm,
          extra: {'isEditing': false},
        ),
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildMonthSelector(
    BuildContext context,
    WidgetRef ref,
    DateTime month,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left),
            onPressed: () => _changeMonth(ref, -1),
            tooltip: 'Mês anterior',
          ),
          Expanded(
            child: Center(
              child: Text(
                _monthLabel(month),
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right),
            onPressed: () => _changeMonth(ref, 1),
            tooltip: 'Próximo mês',
          ),
        ],
      ),
    );
  }

  void _changeMonth(WidgetRef ref, int delta) {
    final current = ref.read(selectedMonthProvider);
    ref.read(selectedMonthProvider.notifier).state =
        DateTime(current.year, current.month + delta, 1);
  }

  String _monthLabel(DateTime month) =>
      '${_monthNames[month.month - 1]} ${month.year}';

  Widget _buildSummary(
    BuildContext context,
    AsyncValue<List<Transaction>> transactionsAsync, {
    List<Transaction>? fallback,
  }) {
    final transactions = transactionsAsync.valueOrNull ?? fallback;
    if (transactions == null) {
      if (transactionsAsync.hasError) {
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Text('Erro ao carregar: ${transactionsAsync.error}'),
        );
      }
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    var income = 0.0;
    var expense = 0.0;
    for (final transaction in transactions) {
      if (transaction.isExpense) {
        expense += transaction.amount;
      } else {
        income += transaction.amount;
      }
    }
    final balance = income - expense;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Expanded(
                  child: _summaryItem('Entradas', income, AppColors.income),
                ),
                Expanded(
                  child: _summaryItem('Saídas', expense, AppColors.expense),
                ),
              ],
            ),
            const Divider(height: 28),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Saldo do mês',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      CurrencyFormatter.format(balance),
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color:
                            balance >= 0 ? AppColors.income : AppColors.expense,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const Deferred(child: _SparklineSection()),
            const Deferred(child: _BudgetBarSection()),
          ],
        ),
      ),
    );
  }

  Widget _summaryItem(String label, double value, Color color) {
    return Column(
      children: [
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 14)),
        const SizedBox(height: 4),
        Text(
          CurrencyFormatter.format(value),
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 16,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _buildTransactionsHeader(BuildContext context, int count) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Lançamentos',
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
          Text(
            count == 1 ? '1 lançamento' : '$count lançamentos',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionsSliver(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<Transaction>> transactionsAsync, {
    List<Transaction>? fallback,
  }) {
    final transactions = transactionsAsync.valueOrNull ?? fallback;
    if (transactions == null) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    if (transactions.isEmpty) {
      return const SliverFillRemaining(
        hasScrollBody: false,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 32),
          child: Center(child: Text('Nenhum lançamento neste mês')),
        ),
      );
    }
    return SliverList.separated(
      itemCount: transactions.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final transaction = transactions[index];
        return TransactionTile(
          transaction: transaction,
          onTap: () => openTransactionOrReceipt(
            context,
            ref,
            transactionId: transaction.id,
            receiptId: transaction.receiptId,
          ),
          onDelete: () => _confirmDelete(context, ref, transaction),
        );
      },
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    Transaction transaction,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Excluir transação'),
        content: Text('Deseja excluir "${transaction.description}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    await ref
        .read(transactionsRepositoryProvider)
        .deleteTransaction(transaction.id);

    ref
      ..invalidate(transactionsListProvider)
      ..invalidate(monthTransactionsProvider)
      ..invalidate(monthlyStatsProvider)
      ..invalidate(recentMonthlyStatsProvider)
      ..invalidate(monthPlanningProvider)
      ..invalidate(planningProgressProvider)
      ..invalidate(planningAlertsProvider)
      ..invalidate(unreadAlertsProvider)
      ..invalidate(monthlyIncomeProvider)
      ..invalidate(incomeAttributionProvider)
      ..invalidate(monthSpentTotalProvider)
      ..invalidate(cardsWithSpentProvider)
      ..invalidate(cardCategorySpendingProvider)
      ..invalidate(cardForecastProvider)
      ..invalidate(dashboardInsightsProvider)
      ..invalidate(monthlyWrappedProvider);

    for (final scope in BudgetScope.values) {
      ref.read(planningRepositoryProvider).checkAndCreateAlertsInBackground(
            month: transaction.date,
            scope: scope,
          );
    }
  }
}

class _SparklineSection extends ConsumerWidget {
  const _SparklineSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(recentMonthlyStatsProvider).valueOrNull ??
        const <MonthlyStats>[];
    if (stats.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        const Divider(height: 24),
        BalanceSparkline(stats: stats),
      ],
    );
  }
}

/// Barra compacta de orçamento do mês (gasto vs planejado).
class _BudgetBarSection extends ConsumerWidget {
  const _BudgetBarSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(monthPlanningProvider).valueOrNull;
    final spent = ref.watch(monthSpentTotalProvider).valueOrNull ?? 0.0;
    if (plan == null || plan.monthlyBudget <= 0) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: _BudgetBar(spent: spent, budget: plan.monthlyBudget),
    );
  }
}

class _BudgetBar extends StatelessWidget {
  const _BudgetBar({required this.spent, required this.budget});

  final double spent;
  final double budget;

  @override
  Widget build(BuildContext context) {
    final ratio = budget <= 0 ? 0.0 : (spent / budget).clamp(0.0, 1.0);
    final over = spent > budget;
    final color = over
        ? AppColors.expense
        : (ratio > 0.8 ? AppColors.warning : AppColors.income);

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Orçamento do mês',
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
            ),
            Text(
              '${CurrencyFormatter.format(spent)} / ${CurrencyFormatter.format(budget)}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 6,
            backgroundColor: color.withOpacity(0.15),
            color: color,
          ),
        ),
      ],
    );
  }
}

/// Botão da AppBar que leva para revisão de capturas quando há pendentes.
class _CaptureReviewBadgeButton extends ConsumerWidget {
  const _CaptureReviewBadgeButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final countAsync = ref.watch(pendingCapturesCountProvider);
    final count = countAsync.valueOrNull ?? 0;

    return IconButton(
      icon: Badge(
        isLabelVisible: count > 0,
        label: Text('$count'),
        child: const Icon(Icons.fact_check_outlined),
      ),
      tooltip: 'Capturas pendentes',
      onPressed: () => context.push(RouteNames.captureReview),
    );
  }
}

/// Aviso visível quando o sistema bloqueia as notificações.
class _NotificationBanner extends ConsumerWidget {
  const _NotificationBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final permissions = ref.watch(notificationPermissionsProvider).valueOrNull;
    if (permissions == null || permissions.canNotify) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Material(
        color: AppColors.warning.withOpacity(0.14),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () async {
            final result =
                await NotificationPermissionService.instance.request();
            ref.invalidate(notificationPermissionsProvider);
            if (result.canNotify) {
              unawaited(
                TransactionReminderService.instance
                    .syncAllFromDatabase(db.AppDatabase()),
              );
            } else {
              await NotificationPermissionService.instance.openSystemSettings();
            }
          },
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(
                  Icons.notifications_off_outlined,
                  color: AppColors.warning,
                  size: 20,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Notificações bloqueadas. Toque para ativar lembretes e alertas.',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
                Icon(Icons.chevron_right, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
