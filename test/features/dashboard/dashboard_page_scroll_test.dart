import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuanto_app/core/notifications/notification_permission_service.dart';
import 'package:kuanto_app/core/notifications/notification_permissions_provider.dart';
import 'package:kuanto_app/features/auth/provider/auth_provider.dart';
import 'package:kuanto_app/features/capture_notifications/provider/captured_transactions_provider.dart';
import 'package:kuanto_app/features/credit_cards/provider/credit_cards_provider.dart';
import 'package:kuanto_app/features/dashboard/data/dashboard_snapshot.dart';
import 'package:kuanto_app/features/dashboard/models/monthly_spending_forecast.dart';
import 'package:kuanto_app/features/dashboard/provider/monthly_spending_forecast_provider.dart';
import 'package:kuanto_app/features/dashboard/ui/pages/dashboard_page.dart';
import 'package:kuanto_app/features/insights/models/insights_models.dart';
import 'package:kuanto_app/features/insights/provider/insights_provider.dart';
import 'package:kuanto_app/features/insights/provider/monthly_wrapped_provider.dart';
import 'package:kuanto_app/features/planning/models/planning_models.dart';
import 'package:kuanto_app/features/planning/provider/planning_provider.dart';
import 'package:kuanto_app/features/planning/repository/planning_repository.dart';
import 'package:kuanto_app/features/recurring/models/recurring_models.dart'
    show RecurringTransaction;
import 'package:kuanto_app/features/recurring/provider/recurring_provider.dart';
import 'package:kuanto_app/features/recurring/repository/recurring_repository.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart'
    show MonthlyStats, Transaction;
import 'package:kuanto_app/features/transactions/provider/transactions_provider.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockPlanningRepository extends Mock implements PlanningRepository {}

class _MockRecurringRepository extends Mock implements RecurringRepository {}

void main() {
  final month = DateTime(2026, 11, 1);
  final now = DateTime.now();
  final plan = BudgetPlan(
    id: 'plan-1',
    userId: 'user-1',
    month: month,
    monthlyBudget: 0,
    manualIncome: 0,
    categories: const <CategoryBudget>[],
    createdAt: month,
    updatedAt: month,
  );
  final transactions = [
    for (var i = 0; i < 15; i++)
      Transaction(
        id: 'tx-$i',
        userId: 'user-1',
        amount: 10.0 + i,
        description: 'Lançamento ${i + 1}',
        date: DateTime(month.year, month.month, 10),
        isExpense: i.isEven,
        createdAt: DateTime(month.year, month.month, 10),
        updatedAt: DateTime(month.year, month.month, 10),
      ),
  ];

  late _MockPlanningRepository planningRepository;
  late _MockRecurringRepository recurringRepository;

  setUpAll(() {
    registerFallbackValue(DateTime(2026, 1, 1));
    registerFallbackValue(BudgetScope.individual);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({
      monthlyWrappedSeenKey(previousClosedMonth()): true,
    });

    planningRepository = _MockPlanningRepository();
    when(
      () => planningRepository.getOrCreatePlanForMonth(
        any(),
        scope: any(named: 'scope'),
      ),
    ).thenAnswer((_) async => plan);

    recurringRepository = _MockRecurringRepository();
    when(
      () => recurringRepository.getRecurring(
        forceRefresh: any(named: 'forceRefresh'),
      ),
    ).thenAnswer((_) async => const <RecurringTransaction>[]);
  });

  Widget buildApp() {
    return ProviderScope(
      overrides: [
        currentUserProvider.overrideWithValue(null),
        selectedMonthProvider.overrideWith((ref) => month),
        monthTransactionsProvider.overrideWith((ref) async => transactions),
        dashboardSnapshotProvider.overrideWith((ref) async => null),
        notificationPermissionsProvider.overrideWith(
          (ref) async => const NotificationPermissions(
            status: NotificationPermissionStatus.granted,
            canScheduleExact: true,
            exactAlarmsSupported: true,
          ),
        ),
        pendingCapturesCountProvider.overrideWith(
          (ref) => Stream<int>.value(0),
        ),
        recentMonthlyStatsProvider.overrideWith(
          (ref) async => const <MonthlyStats>[],
        ),
        planningRepositoryProvider.overrideWithValue(planningRepository),
        monthSpentTotalProvider.overrideWith((ref) async => 0.0),
        recurringRepositoryProvider.overrideWithValue(recurringRepository),
        cardsWithSpentProvider(DateTime(now.year, now.month))
            .overrideWith((ref) async => const <CardWithSpent>[]),
        dashboardInsightsProvider.overrideWith(
          (ref) async => const DashboardInsights.empty(),
        ),
        monthlySpendingForecastProvider.overrideWith(
          (ref) async => MonthSpendingForecast(
            month: month,
            expectedIncome: 0,
            actualIncomeSoFar: 0,
            nonCardSpentSoFar: 0,
            openInvoicesTotal: 0,
            paidInvoicesTotal: 0,
            pendingRecurringExpenses: 0,
            reserveAmount: 0,
            totalCommitted: 0,
            availableForRestOfMonth: 0,
            dailySafeLimit: 0,
            daysRemaining: 0,
            totalDaysInMonth: 30,
            isPastMonth: false,
            isFutureMonth: false,
            isOverBudget: false,
            openInvoices: const <OpenInvoiceSummary>[],
          ),
        ),
      ],
      child: const MaterialApp(home: DashboardPage()),
    );
  }

  testWidgets('resumo e lançamentos rolam juntos no mesmo CustomScrollView',
      (tester) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    expect(find.byType(CustomScrollView), findsOneWidget);
    expect(find.text('Saldo do mês'), findsOneWidget);
    final summaryTopBefore = tester.getTopLeft(find.text('Saldo do mês')).dy;

    final scrollable = find.descendant(
      of: find.byType(CustomScrollView),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('Lançamento 15'),
      300,
      scrollable: scrollable,
    );
    await tester.pumpAndSettle();

    final summary = find.text('Saldo do mês');
    if (summary.evaluate().isNotEmpty) {
      final top = tester.getTopLeft(summary).dy;
      expect(top, lessThan(summaryTopBefore));
      expect(top, lessThan(0));
    }

    expect(find.text('Lançamento 15'), findsOneWidget);
  });
}
