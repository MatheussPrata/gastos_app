import 'dart:async';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../models/receipt_price_analytics.dart';
import '../../provider/receipt_price_analytics_provider.dart';

const List<String> _periodLabels = [
  '3m',
  '6m',
  '12m',
  'Tudo',
];

const List<PriceHistoryPeriod> _periodValues = [
  PriceHistoryPeriod.threeMonths,
  PriceHistoryPeriod.sixMonths,
  PriceHistoryPeriod.twelveMonths,
  PriceHistoryPeriod.all,
];

/// Tela de histórico de preços e inflação pessoal baseada nos itens de NFC-e.
class ReceiptPriceHistoryPage extends ConsumerStatefulWidget {
  /// Cria a tela de histórico de preços.
  const ReceiptPriceHistoryPage({super.key});

  @override
  ConsumerState<ReceiptPriceHistoryPage> createState() =>
      _ReceiptPriceHistoryPageState();
}

class _ReceiptPriceHistoryPageState extends ConsumerState<ReceiptPriceHistoryPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _searchController.addListener(() {
      setState(() => _searchQuery = _searchController.text.toLowerCase());
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final analyticsAsync = ref.watch(receiptPriceAnalyticsProvider);
    final selectedPeriod = ref.watch(priceHistoryPeriodProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Histórico de Preços'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Preços & Inflação'),
            Tab(text: 'Top Produtos'),
            Tab(text: 'Estabelecimentos'),
          ],
        ),
      ),
      body: Column(
        children: [
          _PeriodSelector(
            selected: selectedPeriod,
            onSelected: (period) {
              ref.read(priceHistoryPeriodProvider.notifier).state = period;
            },
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: SearchBar(
              controller: _searchController,
              hintText: 'Buscar produto...',
              leading: const Icon(Icons.search),
              trailing: _searchQuery.isNotEmpty
                  ? [
                      IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      ),
                    ]
                  : null,
            ),
          ),
          Expanded(
            child: analyticsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(
                child: EmptyState(
                  icon: Icons.error_outline,
                  title: 'Erro ao carregar dados',
                  message: error.toString(),
                ),
              ),
              data: (analytics) => TabBarView(
                controller: _tabController,
                children: [
                  _PricesTab(
                    analytics: analytics,
                    searchQuery: _searchQuery,
                  ),
                  _TopProductsTab(
                    analytics: analytics,
                    searchQuery: _searchQuery,
                  ),
                  _EstablishmentsTab(analytics: analytics),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PeriodSelector extends StatelessWidget {
  const _PeriodSelector({
    required this.selected,
    required this.onSelected,
  });

  final PriceHistoryPeriod selected;
  final ValueChanged<PriceHistoryPeriod> onSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: SegmentedButton<PriceHistoryPeriod>(
        showSelectedIcon: false,
        segments: [
          for (var i = 0; i < _periodValues.length; i++)
            ButtonSegment<PriceHistoryPeriod>(
              value: _periodValues[i],
              label: Text(_periodLabels[i]),
            ),
        ],
        selected: {selected},
        onSelectionChanged: (selection) => onSelected(selection.first),
      ),
    );
  }
}

class _PricesTab extends StatelessWidget {
  const _PricesTab({
    required this.analytics,
    required this.searchQuery,
  });

  final ReceiptPriceAnalytics analytics;
  final String searchQuery;

  @override
  Widget build(BuildContext context) {
    if (analytics.productHistories.isEmpty && analytics.totalReceiptsAnalyzed == 0) {
      return _EmptyAnalytics(onScan: () {});
    }

    final filtered = analytics.productHistories
        .where((h) => h.displayName.toLowerCase().contains(searchQuery))
        .toList();

    if (filtered.isEmpty) {
      return const EmptyState(
        icon: Icons.search_off,
        title: 'Nenhum produto encontrado',
        message: 'Ajuste a busca ou o período selecionado.',
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        _SummaryCard(analytics: analytics),
        for (final history in filtered)
          _ProductHistoryCard(
            history: history,
            onTap: () => unawaited(_showProductDetail(context, history)),
          ),
      ],
    );
  }

  Future<void> _showProductDetail(
    BuildContext context,
    ProductPriceHistory history,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        builder: (context, scrollController) {
          return SingleChildScrollView(
            controller: scrollController,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    history.displayName,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  _ProductPriceChart(points: history.points),
                  const SizedBox(height: 20),
                  Text(
                    'Histórico de compras',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  for (final point in history.points.reversed)
                    _ProductHistoryRow(point: point),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _TopProductsTab extends StatelessWidget {
  const _TopProductsTab({
    required this.analytics,
    required this.searchQuery,
  });

  final ReceiptPriceAnalytics analytics;
  final String searchQuery;

  @override
  Widget build(BuildContext context) {
    if (analytics.topProductsBySpend.isEmpty) {
      return _EmptyAnalytics(onScan: () {});
    }

    final filtered = analytics.topProductsBySpend
        .where((p) => p.displayName.toLowerCase().contains(searchQuery))
        .toList();

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        _SummaryCard(analytics: analytics),
        for (final product in filtered)
          _RankingCard(
            title: product.displayName,
            subtitle:
                '${product.purchaseCount} ${product.purchaseCount == 1 ? 'compra' : 'compras'}',
            value: CurrencyFormatter.format(product.totalSpent),
            trailing: CurrencyFormatter.format(product.averageUnitPrice),
            trailingLabel: 'média',
          ),
      ],
    );
  }
}

class _EstablishmentsTab extends StatelessWidget {
  const _EstablishmentsTab({required this.analytics});

  final ReceiptPriceAnalytics analytics;

  @override
  Widget build(BuildContext context) {
    if (analytics.establishmentRankings.isEmpty) {
      return _EmptyAnalytics(onScan: () {});
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        _SummaryCard(analytics: analytics),
        for (final establishment in analytics.establishmentRankings)
          _RankingCard(
            title: establishment.establishmentName,
            subtitle:
                '${establishment.visitCount} ${establishment.visitCount == 1 ? 'visita' : 'visitas'}',
            value: CurrencyFormatter.format(establishment.totalSpent),
            trailing: CurrencyFormatter.format(establishment.averageTicket),
            trailingLabel: 'ticket médio',
          ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.analytics});

  final ReceiptPriceAnalytics analytics;

  @override
  Widget build(BuildContext context) {
    final inflation = analytics.personalInflationPercent;
    final inflationColor = inflation > 0 ? Colors.red.shade700 : Colors.green.shade700;

    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Inflação Pessoal',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${inflation >= 0 ? '+' : ''}${inflation.toStringAsFixed(1)}%',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: inflationColor,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _SummaryItem(
                      label: 'Cupons',
                      value: '${analytics.totalReceiptsAnalyzed}',
                    ),
                    const SizedBox(height: 8),
                    _SummaryItem(
                      label: 'Itens',
                      value: '${analytics.totalItemsAnalyzed}',
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryItem extends StatelessWidget {
  const _SummaryItem({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
        ),
        Text(
          value,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

class _ProductHistoryCard extends StatelessWidget {
  const _ProductHistoryCard({
    required this.history,
    required this.onTap,
  });

  final ProductPriceHistory history;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final variation = history.priceVariationPercent;
    final variationColor = variation > 0
        ? Colors.red.shade700
        : (variation < 0 ? Colors.green.shade700 : Colors.grey.shade700);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      history.displayName,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: variationColor.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${variation >= 0 ? '+' : ''}${variation.toStringAsFixed(1)}%',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: variationColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _PriceColumn(
                    label: 'Atual',
                    value: CurrencyFormatter.format(history.latestPrice),
                  ),
                  _PriceColumn(
                    label: 'Média',
                    value: CurrencyFormatter.format(history.averagePrice),
                    alignment: CrossAxisAlignment.center,
                  ),
                  _PriceColumn(
                    label: 'Mínimo',
                    value: CurrencyFormatter.format(history.minPrice),
                    alignment: CrossAxisAlignment.end,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'Mais barato em: ${history.cheapestPoint.establishmentName} '
                '(${CurrencyFormatter.format(history.cheapestPoint.unitPrice)})',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.green.shade700,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PriceColumn extends StatelessWidget {
  const _PriceColumn({
    required this.label,
    required this.value,
    this.alignment = CrossAxisAlignment.start,
  });

  final String label;
  final String value;
  final CrossAxisAlignment alignment;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: alignment,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
        ),
        Text(
          value,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

class _RankingCard extends StatelessWidget {
  const _RankingCard({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.trailing,
    required this.trailingLabel,
  });

  final String title;
  final String subtitle;
  final String value;
  final String trailing;
  final String trailingLabel;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '$trailingLabel: $trailing',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductPriceChart extends StatelessWidget {
  const _ProductPriceChart({required this.points});

  final List<ProductPricePoint> points;

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) {
      return const SizedBox.shrink();
    }

    final scheme = Theme.of(context).colorScheme;
    final spots = points
        .asMap()
        .entries
        .map((e) => FlSpot(e.key.toDouble(), e.value.unitPrice))
        .toList();
    final values = spots.map((s) => s.y);
    final lowest = values.reduce(math.min);
    final highest = values.reduce(math.max);
    final pad = highest == lowest ? math.max<double>(highest.abs() * 0.15, 1) : (highest - lowest) * 0.2;
    final minY = math.max<double>(0, lowest - pad);
    final maxY = highest + pad;
    final interval = math.max<double>((maxY - minY) / 4, 1);

    return SizedBox(
      height: 180,
      child: LineChart(
        LineChartData(
          minX: spots.length == 1 ? -0.5 : 0,
          maxX: spots.length == 1 ? 0.5 : (spots.length - 1).toDouble(),
          minY: minY,
          maxY: maxY,
          borderData: FlBorderData(show: false),
          gridData: FlGridData(
            drawVerticalLine: false,
            horizontalInterval: interval,
            getDrawingHorizontalLine: (_) => FlLine(
              color: Colors.grey.withOpacity(0.18),
            ),
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                reservedSize: 52,
                interval: interval,
                getTitlesWidget: (value, _) {
                  return Text(
                    CurrencyFormatter.format(value),
                    style: TextStyle(
                      fontSize: 9,
                      color: Colors.grey.shade500,
                    ),
                  );
                },
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                reservedSize: 28,
                interval: 1,
                getTitlesWidget: (value, _) {
                  if ((value - value.roundToDouble()).abs() > 0.01) {
                    return const SizedBox.shrink();
                  }
                  final index = value.round();
                  if (index < 0 || index >= points.length) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      DateFormatter.formatDayMonth(points[index].date),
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
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => Colors.black87,
              getTooltipItems: (touchedSpots) => touchedSpots.map((spot) {
                final index = spot.x.round();
                if (index < 0 || index >= points.length) return null;
                final point = points[index];
                return LineTooltipItem(
                  '${DateFormatter.formatDayMonth(point.date)}\n'
                  '${CurrencyFormatter.format(point.unitPrice)}',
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
                show: spots.length <= 16,
                getDotPainter: (spot, _, __, ___) => FlDotCirclePainter(
                  radius: 3,
                  color: scheme.primary,
                  strokeWidth: 1.5,
                  strokeColor: scheme.surface,
                ),
              ),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  colors: [
                    scheme.primary.withOpacity(0.20),
                    scheme.primary.withOpacity(0),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductHistoryRow extends StatelessWidget {
  const _ProductHistoryRow({required this.point});

  final ProductPricePoint point;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  point.establishmentName,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  DateFormatter.formatDayMonthYear(point.date),
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
          Text(
            CurrencyFormatter.format(point.unitPrice),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _EmptyAnalytics extends StatelessWidget {
  const _EmptyAnalytics({required this.onScan});

  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.receipt_long_outlined,
      title: 'Ainda não há dados suficientes',
      message:
          'Escaneie cupons fiscais NFC-e para acompanhar a variação de preços '
          'dos produtos que você compra.',
      actionLabel: 'Escanear cupom',
      onAction: onScan,
      height: 260,
    );
  }
}
