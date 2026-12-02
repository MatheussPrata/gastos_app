import 'dart:async';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:kuanto_app/core/theme/app_theme.dart';
import 'package:kuanto_app/core/utils/formatters.dart';
import 'package:kuanto_app/core/widgets/empty_state.dart';
import 'package:kuanto_app/features/insights/models/monthly_wrapped.dart';
import 'package:kuanto_app/features/insights/provider/monthly_wrapped_provider.dart';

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

const int _slideCount = 4;

/// Tela interativa com o resumo do mês encerrado, no estilo "Wrapped".
class MonthlyWrappedPage extends ConsumerStatefulWidget {
  const MonthlyWrappedPage({super.key, this.initialClosedMonth});

  final DateTime? initialClosedMonth;

  @override
  ConsumerState<MonthlyWrappedPage> createState() => _MonthlyWrappedPageState();
}

class _MonthlyWrappedPageState extends ConsumerState<MonthlyWrappedPage> {
  late final PageController _pageController;
  DateTime? _selectedClosedMonth;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _selectedClosedMonth = widget.initialClosedMonth == null
        ? null
        : _normalizeMonth(widget.initialClosedMonth!);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wrappedAsync =
        ref.watch(monthlyWrappedProvider(_selectedClosedMonth));
    final displayMonth = _selectedClosedMonth ?? previousClosedMonth();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Fechamento do mês'),
        actions: [
          PopupMenuButton<DateTime>(
            tooltip: 'Escolher mês fechado',
            initialValue: displayMonth,
            onSelected: _selectMonth,
            itemBuilder: (context) => [
              for (final month in _selectableMonths())
                PopupMenuItem<DateTime>(
                  value: month,
                  child: Text(_monthLabel(month)),
                ),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Text(
                    _monthLabel(displayMonth),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Icon(Icons.arrow_drop_down),
                ],
              ),
            ),
          ),
        ],
      ),
      body: wrappedAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Erro ao montar o fechamento: $error'),
          ),
        ),
        data: _buildContent,
      ),
    );
  }

  Widget _buildContent(MonthlyWrapped wrapped) {
    if (!wrapped.hasData) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            EmptyState(
              icon: Icons.event_note_outlined,
              title: 'Nada por aqui ainda',
              message: 'Não encontramos lançamentos em '
                  '${_monthLabel(wrapped.closedMonth)}.',
            ),
            TextButton(
              onPressed: () => context.pop(),
              child: const Text('Voltar'),
            ),
          ],
        ),
      );
    }

    _markLatestAsSeen(wrapped);

    return Column(
      children: [
        _SlideProgress(current: _page, total: _slideCount),
        Expanded(
          child: PageView(
            controller: _pageController,
            onPageChanged: (index) => setState(() => _page = index),
            children: [
              _SummarySlide(wrapped: wrapped),
              _HighlightsSlide(wrapped: wrapped),
              _GoalsSlide(wrapped: wrapped),
              _BalanceHistorySlide(wrapped: wrapped),
            ],
          ),
        ),
        _NavigationBar(
          page: _page,
          onBack: _previousPage,
          onNext: _nextPage,
          onFinish: () => context.pop(),
        ),
      ],
    );
  }

  void _markLatestAsSeen(MonthlyWrapped wrapped) {
    final latest = previousClosedMonth();
    if (!_isSameMonth(wrapped.closedMonth, latest)) return;

    final notifier = ref.read(monthlyWrappedSeenProvider.notifier);
    if (notifier.isSeen(wrapped.closedMonth)) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(notifier.markSeen(wrapped.closedMonth));
    });
  }

  void _selectMonth(DateTime month) {
    setState(() {
      _selectedClosedMonth = month;
      _page = 0;
    });
    if (_pageController.hasClients) {
      _pageController.jumpToPage(0);
    }
  }

  void _nextPage() {
    unawaited(
      _pageController.nextPage(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
      ),
    );
  }

  void _previousPage() {
    unawaited(
      _pageController.previousPage(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
      ),
    );
  }

  Iterable<DateTime> _selectableMonths() sync* {
    final latest = previousClosedMonth();
    for (var offset = 0; offset < 24; offset++) {
      yield DateTime(latest.year, latest.month - offset, 1);
    }
  }

  static DateTime _normalizeMonth(DateTime month) =>
      DateTime(month.year, month.month, 1);

  static bool _isSameMonth(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month;

  String _monthLabel(DateTime month) =>
      '${_monthNames[month.month - 1]} ${month.year}';
}

class _SlideProgress extends StatelessWidget {
  const _SlideProgress({required this.current, required this.total});

  final int current;
  final int total;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
      child: Row(
        children: [
          for (var index = 0; index < total; index++) ...[
            if (index > 0) const SizedBox(width: 6),
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                height: 4,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2),
                  color: index <= current
                      ? scheme.primary
                      : scheme.onSurface.withOpacity(0.12),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NavigationBar extends StatelessWidget {
  const _NavigationBar({
    required this.page,
    required this.onBack,
    required this.onNext,
    required this.onFinish,
  });

  final int page;
  final VoidCallback onBack;
  final VoidCallback onNext;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    final isLast = page == _slideCount - 1;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        child: Row(
          children: [
            if (page > 0) ...[
              TextButton.icon(
                onPressed: onBack,
                icon: const Icon(Icons.arrow_back, size: 18),
                label: const Text('Voltar'),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: FilledButton.icon(
                onPressed: isLast ? onFinish : onNext,
                icon: Icon(
                  isLast ? Icons.check : Icons.arrow_forward,
                  size: 18,
                ),
                label: Text(isLast ? 'Concluir' : 'Próximo'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SlideScroll extends StatelessWidget {
  const _SlideScroll({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: child,
    );
  }
}

class _SummarySlide extends StatelessWidget {
  const _SummarySlide({required this.wrapped});

  final MonthlyWrapped wrapped;

  @override
  Widget build(BuildContext context) {
    final positive = wrapped.savings >= 0;
    final savingsColor = positive ? AppColors.income : AppColors.expense;

    return _SlideScroll(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _MonthHero(month: wrapped.closedMonth),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _ValueCard(
                  label: 'Receitas',
                  value: CurrencyFormatter.format(wrapped.income),
                  icon: Icons.south_west,
                  color: AppColors.income,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _ValueCard(
                  label: 'Despesas',
                  value: CurrencyFormatter.format(wrapped.expense),
                  icon: Icons.north_east,
                  color: AppColors.expense,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _ValueCard(
            label: positive ? 'Você economizou' : 'Saldo do mês',
            value: CurrencyFormatter.format(wrapped.savings),
            icon: Icons.savings_outlined,
            color: savingsColor,
            subtitle:
                'Taxa de economia: ${(wrapped.savingsRate * 100).toStringAsFixed(0)}%',
          ),
          const SizedBox(height: 12),
          _ComparisonCard(wrapped: wrapped),
          const SizedBox(height: 12),
          _CountCard(count: wrapped.transactionCount),
        ],
      ),
    );
  }
}

class _MonthHero extends StatelessWidget {
  const _MonthHero({required this.month});

  final DateTime month;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          colors: [scheme.primary, KuantoColors.mint],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'SEU MÊS EM NÚMEROS',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 11,
              letterSpacing: 1.2,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _monthTitle(month),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Um panorama do que entrou, saiu e sobrou.',
            style: TextStyle(color: Colors.white70, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _ValueCard extends StatelessWidget {
  const _ValueCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.subtitle,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 18, color: color),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ComparisonCard extends StatelessWidget {
  const _ComparisonCard({required this.wrapped});

  final MonthlyWrapped wrapped;

  @override
  Widget build(BuildContext context) {
    final delta = wrapped.savingsDelta;
    final improved = delta >= 0;
    final deltaColor = improved ? AppColors.income : AppColors.expense;
    final expenseChange = wrapped.expenseChangePercent;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Comparado ao mês anterior',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(
                  improved ? Icons.trending_up : Icons.trending_down,
                  color: deltaColor,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${improved ? '+' : ''}${CurrencyFormatter.format(delta)} '
                    'em economia',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: deltaColor,
                    ),
                  ),
                ),
              ],
            ),
            if (expenseChange != null) ...[
              const SizedBox(height: 8),
              Text(
                expenseChange >= 0
                    ? 'Seus gastos subiram '
                        '${expenseChange.toStringAsFixed(0)}%'
                    : 'Seus gastos caíram '
                        '${expenseChange.abs().toStringAsFixed(0)}%',
                style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CountCard extends StatelessWidget {
  const _CountCard({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: const Icon(Icons.receipt_long_outlined),
        title: Text('$count lançamento${count == 1 ? '' : 's'} no mês'),
        subtitle: const Text('Tudo o que passou pelo seu controle'),
      ),
    );
  }
}

class _HighlightsSlide extends StatelessWidget {
  const _HighlightsSlide({required this.wrapped});

  final MonthlyWrapped wrapped;

  @override
  Widget build(BuildContext context) {
    final growth = wrapped.topGrowingCategory;
    final biggest = wrapped.biggestExpense;

    if (growth == null && biggest == null) {
      return const _SlideScroll(
        child: EmptyState(
          icon: Icons.local_fire_department_outlined,
          title: 'Nenhum destaque de gastos',
          message: 'Não encontramos despesas suficientes para destacar.',
        ),
      );
    }

    return _SlideScroll(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SlideTitle(
            eyebrow: 'DESTAQUES DE GASTOS',
            title: 'O que chamou atenção',
          ),
          const SizedBox(height: 16),
          if (growth != null) _GrowthCard(growth: growth),
          if (growth != null && biggest != null) const SizedBox(height: 12),
          if (biggest != null) _BiggestExpenseCard(expense: biggest),
        ],
      ),
    );
  }
}

class _SlideTitle extends StatelessWidget {
  const _SlideTitle({required this.eyebrow, required this.title});

  final String eyebrow;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          eyebrow,
          style: TextStyle(
            fontSize: 11,
            letterSpacing: 1.2,
            fontWeight: FontWeight.w700,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          title,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
        ),
      ],
    );
  }
}

class _GrowthCard extends StatelessWidget {
  const _GrowthCard({required this.growth});

  final WrappedCategoryGrowth growth;

  @override
  Widget build(BuildContext context) {
    final color = Color(growth.categoryColor);
    final percent = growth.percentChange;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.16),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.trending_up, color: color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Categoria que mais cresceu',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        growth.categoryName,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _MiniStat(
                    label: 'Este mês',
                    value: CurrencyFormatter.format(growth.currentAmount),
                    color: AppColors.expense,
                  ),
                ),
                Expanded(
                  child: _MiniStat(
                    label: 'Mês anterior',
                    value: CurrencyFormatter.format(growth.previousAmount),
                    color: Colors.grey.shade700,
                  ),
                ),
                Expanded(
                  child: _MiniStat(
                    label: 'Aumento',
                    value: '+${CurrencyFormatter.format(growth.deltaAmount)}',
                    color: AppColors.expense,
                  ),
                ),
              ],
            ),
            if (percent != null) ...[
              const SizedBox(height: 12),
              Text(
                '${percent.toStringAsFixed(0)}% acima do mês anterior',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.expense,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _BiggestExpenseCard extends StatelessWidget {
  const _BiggestExpenseCard({required this.expense});

  final WrappedHighlightTransaction expense;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.expense.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.local_fire_department_outlined,
                color: AppColors.expense,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Maior gasto único',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    expense.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${expense.categoryName} • '
                    '${DateFormatter.formatDayMonth(expense.date)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              CurrencyFormatter.format(expense.amount),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.expense,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GoalsSlide extends StatelessWidget {
  const _GoalsSlide({required this.wrapped});

  final MonthlyWrapped wrapped;

  @override
  Widget build(BuildContext context) {
    if (wrapped.goalsProgress.isEmpty) {
      return const _SlideScroll(
        child: EmptyState(
          icon: Icons.flag_outlined,
          title: 'Nenhuma meta ativa',
          message: 'Crie uma meta para acompanhar seu progresso mês a mês.',
        ),
      );
    }

    return _SlideScroll(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SlideTitle(
            eyebrow: 'PROGRESSO DAS METAS',
            title: 'Você está mais perto',
          ),
          const SizedBox(height: 16),
          for (final goal in wrapped.goalsProgress) ...[
            _GoalCard(goal: goal),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({required this.goal});

  final WrappedGoalProgress goal;

  @override
  Widget build(BuildContext context) {
    final percent = goal.percentComplete.clamp(0.0, 100.0);
    final color = Theme.of(context).colorScheme.primary;
    final delta = goal.deltaFromPreviousMonth;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    goal.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  '${percent.toStringAsFixed(0)}%',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: percent / 100,
                minHeight: 8,
                backgroundColor: color.withOpacity(0.15),
                color: color,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${CurrencyFormatter.format(goal.savedAmount)} de '
                  '${CurrencyFormatter.format(goal.targetAmount)}',
                  style: const TextStyle(fontSize: 12),
                ),
                if (delta != null)
                  Text(
                    '${delta >= 0 ? '+' : ''}'
                    '${CurrencyFormatter.format(delta)} vs. mês anterior',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: delta >= 0 ? AppColors.income : AppColors.expense,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BalanceHistorySlide extends StatelessWidget {
  const _BalanceHistorySlide({required this.wrapped});

  final MonthlyWrapped wrapped;

  @override
  Widget build(BuildContext context) {
    return _SlideScroll(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SlideTitle(
            eyebrow: 'EVOLUÇÃO DO SALDO',
            title: 'Seis meses em perspectiva',
          ),
          const SizedBox(height: 16),
          _BalanceChart(points: wrapped.balanceHistory),
          const SizedBox(height: 16),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    Icons.auto_awesome,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Feche o mês com clareza e comece o próximo com o '
                      'pé direito.',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BalanceChart extends StatelessWidget {
  const _BalanceChart({required this.points});

  final List<WrappedBalancePoint> points;

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) {
      return const EmptyState(
        icon: Icons.show_chart,
        title: 'Sem histórico ainda',
        message: 'Registre lançamentos para ver a evolução do saldo.',
      );
    }

    final scheme = Theme.of(context).colorScheme;
    final spots = <FlSpot>[
      for (var index = 0; index < points.length; index++)
        FlSpot(index.toDouble(), points[index].balance),
    ];
    final values = spots.map((spot) => spot.y);
    final lowest = values.reduce(math.min);
    final highest = values.reduce(math.max);
    final span = (highest - lowest).abs();
    final pad = span == 0 ? math.max(highest.abs() * 0.15, 10.0) : span * 0.2;
    final minY = lowest - pad;
    final maxY = highest + pad;
    final interval = math.max((maxY - minY) / 4, 1.0);
    final showZeroLine = minY <= 0 && maxY >= 0;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 16, 16, 12),
        child: SizedBox(
          height: 260,
          child: LineChart(
            LineChartData(
              minX: points.length == 1 ? -0.5 : 0,
              maxX: points.length == 1 ? 0.5 : (points.length - 1).toDouble(),
              minY: minY,
              maxY: maxY,
              borderData: FlBorderData(show: false),
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: interval,
                getDrawingHorizontalLine: (value) => FlLine(
                  color: Colors.grey.withOpacity(0.18),
                  strokeWidth: 1,
                ),
              ),
              extraLinesData: showZeroLine
                  ? ExtraLinesData(
                      horizontalLines: [
                        HorizontalLine(
                          y: 0,
                          color: Colors.grey.withOpacity(0.5),
                          strokeWidth: 1,
                          dashArray: const [4, 4],
                        ),
                      ],
                    )
                  : null,
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 52,
                    interval: interval,
                    getTitlesWidget: (value, meta) {
                      if ((value - meta.max).abs() < interval * 0.12) {
                        return const SizedBox.shrink();
                      }
                      return Text(
                        _compactCurrency(value),
                        style: TextStyle(
                          fontSize: 10,
                          color: Colors.grey.shade500,
                        ),
                      );
                    },
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 28,
                    interval: 1,
                    getTitlesWidget: (value, meta) {
                      final index = value.round();
                      if (index < 0 || index >= points.length) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          points[index].label,
                          style: TextStyle(
                            fontSize: 9,
                            color: Colors.grey.shade500,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              lineTouchData: LineTouchData(
                enabled: true,
                touchTooltipData: LineTouchTooltipData(
                  fitInsideHorizontally: true,
                  fitInsideVertically: true,
                  getTooltipColor: (_) => Colors.black87,
                  getTooltipItems: (touchedSpots) => touchedSpots.map((spot) {
                    final index = spot.x.round();
                    if (index < 0 || index >= points.length) return null;
                    return LineTooltipItem(
                      '${points[index].label}\n'
                      '${CurrencyFormatter.format(spot.y)}',
                      const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    );
                  }).toList(),
                ),
              ),
              lineBarsData: [
                LineChartBarData(
                  spots: spots,
                  isCurved: true,
                  curveSmoothness: 0.25,
                  barWidth: 3,
                  color: scheme.primary,
                  dotData: FlDotData(
                    show: true,
                    getDotPainter: (spot, percent, bar, index) =>
                        FlDotCirclePainter(
                      radius: 3,
                      color: spot.y >= 0 ? AppColors.income : AppColors.expense,
                      strokeWidth: 1.5,
                      strokeColor: scheme.surface,
                    ),
                  ),
                  belowBarData: BarAreaData(
                    show: true,
                    gradient: LinearGradient(
                      colors: [
                        scheme.primary.withOpacity(0.20),
                        scheme.primary.withOpacity(0.0),
                      ],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _compactCurrency(double value) {
    if (value.abs() < 0.5) return '0';
    final sign = value < 0 ? '-' : '';
    final abs = value.abs();
    if (abs >= 1000000) {
      return '$sign${(abs / 1000000).toStringAsFixed(1)}M'
          .replaceAll('.0M', 'M')
          .replaceAll('.', ',');
    }
    if (abs >= 10000) {
      return '$sign${(abs / 1000).toStringAsFixed(0)}k';
    }
    if (abs >= 1000) {
      return '$sign${(abs / 1000).toStringAsFixed(1)}k'
          .replaceAll('.0k', 'k')
          .replaceAll('.', ',');
    }
    return '$sign${abs.toStringAsFixed(0)}';
  }
}

String _monthTitle(DateTime month) =>
    '${_monthNames[month.month - 1]} ${month.year}';
