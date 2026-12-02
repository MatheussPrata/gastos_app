import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:kuanto_app/core/router/app_router.dart';
import 'package:kuanto_app/core/theme/app_theme.dart';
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

/// Convite para abrir o fechamento do mês encerrado no Dashboard.
class MonthlyWrappedBanner extends ConsumerWidget {
  const MonthlyWrappedBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final closedMonth = previousClosedMonth();
    final seenAsync = ref.watch(monthlyWrappedSeenProvider);
    final seen = seenAsync.valueOrNull;
    if (seen == null) return const SizedBox.shrink();

    final monthKey = monthlyWrappedMonthKey(closedMonth);
    if (seen.contains(monthKey)) return const SizedBox.shrink();

    final wrapped = ref.watch(monthlyWrappedProvider(closedMonth)).valueOrNull;
    if (wrapped == null || !wrapped.hasData) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    final monthLabel = _monthLabel(wrapped.closedMonth);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => context.push(RouteNames.monthlyWrapped),
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: LinearGradient(
                colors: [scheme.primary, KuantoColors.mint],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 8, 16),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.auto_awesome,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Seu fechamento de $monthLabel está pronto!',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Veja como foi seu mês em um resumo rápido.',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 10),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: scheme.primary,
                            minimumSize: const Size(0, 36),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                            ),
                            textStyle: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          onPressed: () =>
                              context.push(RouteNames.monthlyWrapped),
                          child: const Text('Ver resumo'),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Dispensar',
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => unawaited(
                      ref
                          .read(monthlyWrappedSeenProvider.notifier)
                          .markSeen(closedMonth),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _monthLabel(DateTime month) =>
      '${_monthNames[month.month - 1]} ${month.year}';
}
