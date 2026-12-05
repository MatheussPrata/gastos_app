import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuanto_app/core/theme/app_theme.dart';
import 'package:kuanto_app/features/dashboard/models/monthly_spending_forecast.dart';
import 'package:kuanto_app/features/dashboard/provider/monthly_spending_forecast_provider.dart';
import 'package:kuanto_app/features/dashboard/ui/widgets/monthly_forecast_card.dart';

void main() {
  testWidgets('MonthlyForecastCard renderiza, expande e tolera valores não finitos',
      (tester) async {
    final forecast = MonthSpendingForecast(
      month: DateTime(2026, 12, 1),
      expectedIncome: 2000,
      actualIncomeSoFar: 1000,
      nonCardSpentSoFar: 596.28,
      openInvoicesTotal: 0,
      paidInvoicesTotal: 0,
      pendingRecurringExpenses: 0,
      reserveAmount: 0,
      totalCommitted: 596.28,
      availableForRestOfMonth: 1403.72,
      dailySafeLimit: 48.40,
      daysRemaining: 29,
      totalDaysInMonth: 31,
      isPastMonth: false,
      isFutureMonth: false,
      isOverBudget: false,
      openInvoices: const <OpenInvoiceSummary>[],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          monthlySpendingForecastProvider.overrideWith((ref) async => forecast),
        ],
        child: MaterialApp(
          theme: buildDarkTheme(AppColors.primary),
          home: const Scaffold(
            body: SingleChildScrollView(
              child: MonthlyForecastCard(),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Quanto posso gastar por dia'), findsOneWidget);
    expect(find.text('Receitas previstas'), findsNothing);

    await tester.tap(find.byType(InkWell));
    await tester.pumpAndSettle();

    expect(find.text('Receitas previstas'), findsOneWidget);
    expect(find.text('Total comprometido'), findsOneWidget);
    expect(find.text('Disponível no mês'), findsOneWidget);
  });

  testWidgets('MonthlyForecastCard não quebra se valores forem NaN',
      (tester) async {
    final forecast = MonthSpendingForecast(
      month: DateTime(2026, 12, 1),
      expectedIncome: 0,
      actualIncomeSoFar: 0,
      nonCardSpentSoFar: 0,
      openInvoicesTotal: 0,
      paidInvoicesTotal: 0,
      pendingRecurringExpenses: 0,
      reserveAmount: 0,
      totalCommitted: 0,
      availableForRestOfMonth: double.nan,
      dailySafeLimit: double.infinity,
      daysRemaining: 10,
      totalDaysInMonth: 31,
      isPastMonth: false,
      isFutureMonth: false,
      isOverBudget: false,
      openInvoices: const <OpenInvoiceSummary>[],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          monthlySpendingForecastProvider.overrideWith((ref) async => forecast),
        ],
        child: MaterialApp(
          theme: buildDarkTheme(AppColors.primary),
          home: const Scaffold(
            body: SingleChildScrollView(
              child: MonthlyForecastCard(),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Quanto posso gastar por dia'), findsOneWidget);
  });
}
