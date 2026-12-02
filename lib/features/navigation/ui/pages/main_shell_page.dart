import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kuanto_app/core/database/app_database.dart' as db;
import 'package:kuanto_app/core/notifications/notification_permission_service.dart';
import 'package:kuanto_app/core/notifications/notification_permissions_provider.dart';
import 'package:kuanto_app/core/router/app_router.dart';
import 'package:kuanto_app/core/sync/sync_provider.dart';
import 'package:kuanto_app/features/capture_notifications/models/captured_transaction_model.dart';
import 'package:kuanto_app/features/capture_notifications/provider/captured_transactions_provider.dart';
import 'package:kuanto_app/features/capture_notifications/services/share_capture_channel_service.dart';
import 'package:kuanto_app/features/credit_cards/ui/pages/credit_cards_page.dart';
import 'package:kuanto_app/features/dashboard/ui/pages/dashboard_page.dart';
import 'package:kuanto_app/features/home_widgets/models/home_widget_models.dart';
import 'package:kuanto_app/features/home_widgets/services/home_widget_service.dart';
import 'package:kuanto_app/features/imports/services/pdf_statement_parser_service.dart';
import 'package:kuanto_app/features/navigation/provider/navigation_provider.dart';
import 'package:kuanto_app/features/planning/models/planning_models.dart';
import 'package:kuanto_app/features/planning/provider/planning_provider.dart';
import 'package:kuanto_app/features/planning/repository/planning_repository.dart';
import 'package:kuanto_app/features/planning/ui/pages/planning_page.dart';
import 'package:kuanto_app/features/recurring/services/recurring_generator_service.dart';
import 'package:kuanto_app/features/reports/ui/pages/reports_page.dart';
import 'package:kuanto_app/features/sharing/provider/sharing_provider.dart';
import 'package:kuanto_app/features/transactions/provider/transactions_provider.dart';
import 'package:kuanto_app/features/transactions/services/transaction_reminder_service.dart';

/// Main application shell.
///
/// The four primary screens live inside an [IndexedStack] so their state and
/// scroll position are preserved while the user switches tabs. Only the
/// selected index changes, which keeps rebuilds scoped to the shell and the
/// active tab.
class MainShellPage extends ConsumerStatefulWidget {
  const MainShellPage({super.key});

  static const List<Widget> _pages = [
    DashboardPage(),
    CreditCardsPage(),
    PlanningPage(),
    ReportsPage(),
  ];

  @override
  ConsumerState<MainShellPage> createState() => _MainShellPageState();
}

class _LazyIndexedStack extends StatefulWidget {
  const _LazyIndexedStack({required this.index, required this.children});

  final int index;
  final List<Widget> children;

  @override
  State<_LazyIndexedStack> createState() => _LazyIndexedStackState();
}

class _LazyIndexedStackState extends State<_LazyIndexedStack> {
  final Set<int> _loaded = {0};

  @override
  void didUpdateWidget(covariant _LazyIndexedStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    _loaded.add(widget.index);
  }

  @override
  Widget build(BuildContext context) {
    return IndexedStack(
      index: widget.index,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          _loaded.contains(i) ? widget.children[i] : const SizedBox.shrink(),
      ],
    );
  }
}

class _MainShellPageState extends ConsumerState<MainShellPage> {
  StreamSubscription<WidgetLaunchAction>? _widgetActionSub;
  StreamSubscription<SharedContentPayload>? _sharedContentSub;
  StreamSubscription<ParsedBankNotification>? _bankNotificationSub;

  @override
  void initState() {
    super.initState();
    _widgetActionSub =
        HomeWidgetService.instance.actions.listen(_handleWidgetAction);
    _listenSharedContent();
    _listenBankNotifications();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_consumeInitialWidgetAction());
      // Deixa a UI ler o banco local primeiro (offline-first).
      // O sync roda logo depois, sem competir com o 1o frame.
      Future<void>.delayed(const Duration(milliseconds: 900), () {
        if (mounted) _initializeNotificationsAndSync();
      });
      // Consome eventual comprovante compartilhado no cold start.
      unawaited(_consumeInitialSharedContent());
      // Consome eventuais notificações bancárias enfileiradas em segundo plano.
      unawaited(_consumePendingBankNotifications());
    });
  }

  @override
  void dispose() {
    unawaited(_widgetActionSub?.cancel());
    unawaited(_sharedContentSub?.cancel());
    unawaited(_bankNotificationSub?.cancel());
    super.dispose();
  }

  Future<void> _consumeInitialWidgetAction() async {
    final action = await HomeWidgetService.instance.consumeInitialAction();
    if (action != null && mounted) {
      _handleWidgetAction(action);
    }
  }

  void _handleWidgetAction(WidgetLaunchAction action) {
    if (!mounted) return;
    switch (action.route) {
      case 'add_expense':
        ref.read(bottomNavIndexProvider.notifier).state = AppTab.home;
        context.go(RouteNames.dashboard);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          unawaited(
            context.push(
              RouteNames.transactionForm,
              extra: {'isEditing': false, 'isExpense': true},
            ),
          );
        });
      case 'add_income':
        ref.read(bottomNavIndexProvider.notifier).state = AppTab.home;
        context.go(RouteNames.dashboard);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          unawaited(
            context.push(
              RouteNames.transactionForm,
              extra: {'isEditing': false, 'isExpense': false},
            ),
          );
        });
      case 'scan_receipt':
        ref.read(bottomNavIndexProvider.notifier).state = AppTab.home;
        context.go(RouteNames.dashboard);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          unawaited(context.push(RouteNames.receiptScanner));
        });
      case 'reports':
        if (action.period != null) {
          ref.read(reportPeriodProvider.notifier).state =
              action.period!.toReportPeriod();
          if (action.period == HomeWidgetPeriod.month) {
            final now = DateTime.now();
            ref.read(selectedMonthProvider.notifier).state =
                DateTime(now.year, now.month, 1);
          }
        }
        ref.read(bottomNavIndexProvider.notifier).state = AppTab.reports;
        context.go(RouteNames.dashboard);
      case 'planning':
        ref.read(bottomNavIndexProvider.notifier).state = AppTab.planning;
        context.go(RouteNames.dashboard);
      case 'cards':
        ref.read(bottomNavIndexProvider.notifier).state = AppTab.cards;
        context.go(RouteNames.dashboard);
      default:
        ref.read(bottomNavIndexProvider.notifier).state = AppTab.home;
        context.go(RouteNames.dashboard);
    }
  }

  Future<void> _initializeNotificationsAndSync() async {
    var totalGenerated = 0;
    try {
      await NotificationPermissionService.instance.requestOnceIfNeverPrompted();
      if (!mounted) return;
      ref.invalidate(notificationPermissionsProvider);

      final genBeforeSync = await ref
          .read(recurringGeneratorServiceProvider)
          .generateDueTransactions();
      totalGenerated += genBeforeSync.generatedCount;
      if (!mounted) return;

      await TransactionReminderService.instance
          .syncAllFromDatabase(db.AppDatabase());

      if (mounted) {
        final now = DateTime.now();
        for (final scope in BudgetScope.values) {
          ref.read(planningRepositoryProvider).checkAndCreateAlertsInBackground(
                month: now,
                scope: scope,
              );
        }
      }
    } catch (_) {}

    await _silentSync();

    try {
      if (!mounted) return;
      final genAfterSync = await ref
          .read(recurringGeneratorServiceProvider)
          .generateDueTransactions();
      totalGenerated += genAfterSync.generatedCount;
      if (totalGenerated > 0 && mounted) {
        invalidateSyncedData(ref);
        final now = DateTime.now();
        for (final scope in BudgetScope.values) {
          ref.read(planningRepositoryProvider).checkAndCreateAlertsInBackground(
                month: now,
                scope: scope,
              );
        }
      }
      if (mounted) {
        HomeWidgetService.instance.scheduleSync();
      }
    } catch (_) {}
  }

  Future<void> _silentSync() async {
    try {
      // Restaura num aparelho vazio e envia o que ficou pendente.
      await runStartupSync(ref);
      await runSharingSync(ref);
      if (mounted) {
        unawaited(
          TransactionReminderService.instance
              .syncAllFromDatabase(db.AppDatabase()),
        );
      }
    } catch (_) {
      // Offline or not configured: local data continues to work.
    }
  }

  void _listenSharedContent() {
    try {
      final service = ref.read(shareCaptureChannelServiceProvider);
      _sharedContentSub = service.onSharedContent.listen(
        _handleSharedContent,
        onError: (_) {},
      );
    } catch (_) {
      // Fallback silencioso fora do Android/emuladores sem plugin.
    }
  }

  void _listenBankNotifications() {
    try {
      final service = ref.read(notificationListenerChannelServiceProvider);
      _bankNotificationSub = service.onNotificationCaptured.listen(
        (notification) {
          if (!mounted) return;
          unawaited(ingestBankNotification(ref, notification));
        },
        onError: (_) {},
      );
    } catch (_) {
      // Fallback silencioso fora do Android/emuladores sem plugin.
    }
  }

  Future<void> _consumePendingBankNotifications() async {
    try {
      await consumePendingBankNotifications(ref);
    } catch (_) {
      // Falha silenciosa fora do Android.
    }
  }

  Future<void> _consumeInitialSharedContent() async {
    try {
      final service = ref.read(shareCaptureChannelServiceProvider);
      final payload = await service.consumeInitialSharedContent();
      if (payload == null || !mounted) return;
      await _handleSharedContentAsync(payload);
    } catch (_) {
      // Falha silenciosa: o usuário pode colar o comprovante manualmente.
    }
  }

  void _handleSharedContent(SharedContentPayload payload) {
    if (!mounted) return;
    unawaited(_handleSharedContentAsync(payload));
  }

  Future<void> _handleSharedContentAsync(SharedContentPayload payload) async {
    if (!mounted) return;
    final filePath = payload.filePath;
    final isPdf = payload.mimeType == 'application/pdf' ||
        (payload.fileName?.toLowerCase().endsWith('.pdf') ?? false) ||
        (filePath?.toLowerCase().endsWith('.pdf') ?? false);

    if (isPdf && filePath != null && filePath.isNotEmpty) {
      try {
        final file = File(filePath);
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          final fileName = (payload.fileName?.isNotEmpty == true)
              ? payload.fileName!
              : filePath.split('/').last;
          final extractedText = PdfStatementParserService.extractText(bytes);
          final parsedStatement =
              PdfStatementParserService.parseText(extractedText, fileName);

          if (parsedStatement.transactions.isNotEmpty && mounted) {
            unawaited(
              context.push(
                RouteNames.imports,
                extra: {
                  'filePath': filePath,
                  'fileName': fileName,
                },
              ),
            );
            return;
          }

          // PDF sem lista de fatura (ex.: comprovante único de Pix em PDF):
          // tenta extrair como comprovante compartilhado usando o texto do PDF.
          if (extractedText.trim().isNotEmpty) {
            await _ingestAndRoute(
              subject: payload.subject,
              text: extractedText,
              fileName: fileName,
              mimeType: payload.mimeType,
            );
            return;
          }
        }
      } catch (_) {
        // Segue para fallback padrão abaixo.
      }
    }

    await _ingestAndRoute(
      subject: payload.subject,
      text: payload.bestText,
      fileName: payload.fileName,
      mimeType: payload.mimeType,
    );
  }

  Future<void> _ingestAndRoute({
    String? subject,
    String? text,
    String? fileName,
    String? mimeType,
  }) async {
    try {
      final capture = await ingestSharedContent(
        ref,
        subject: subject,
        text: text,
        fileName: fileName,
        mimeType: mimeType,
      );
      if (capture == null || !mounted) return;
      _routeAfterSharedCapture(capture);
    } catch (_) {}
  }

  void _routeAfterSharedCapture(CapturedTransaction capture) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (capture.amount > 0) {
      context.push(RouteNames.captureReview);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Comprovante recebido: ${capture.description}',
          ),
        ),
      );
    } else {
      // Imagem/PDF sem valor detectável: abre formulário para completar.
      context.push(
        RouteNames.transactionForm,
        extra: {
          'isEditing': false,
          'isExpense': capture.isExpense,
          'capturedTransaction': capture,
        },
      );
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Comprovante recebido. Informe o valor para continuar.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedIndex = ref.watch(bottomNavIndexProvider);
    final unreadAlerts = ref.watch(unreadAlertCountProvider);

    return PopScope(
      // On secondary tabs, back returns to the home tab before exiting.
      canPop: selectedIndex == AppTab.home,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        ref.read(bottomNavIndexProvider.notifier).state = AppTab.home;
      },
      child: Scaffold(
        body: _LazyIndexedStack(
          index: selectedIndex,
          children: MainShellPage._pages,
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(28),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.12),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: NavigationBar(
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  height: 68,
                  selectedIndex: selectedIndex,
          onDestinationSelected: (index) {
            if (index == selectedIndex) return;
            ref.read(bottomNavIndexProvider.notifier).state = index;
          },
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home),
              label: 'Início',
              tooltip: 'Início',
            ),
            const NavigationDestination(
              icon: Icon(Icons.credit_card_outlined),
              selectedIcon: Icon(Icons.credit_card),
              label: 'Cartões',
              tooltip: 'Cartões de crédito',
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: unreadAlerts > 0,
                label: Text('$unreadAlerts'),
                child: const Icon(Icons.savings_outlined),
              ),
              selectedIcon: Badge(
                isLabelVisible: unreadAlerts > 0,
                label: Text('$unreadAlerts'),
                child: const Icon(Icons.savings),
              ),
              label: 'Planejamento',
              tooltip: 'Planejamento financeiro',
            ),
            const NavigationDestination(
              icon: Icon(Icons.bar_chart_outlined),
              selectedIcon: Icon(Icons.bar_chart),
              label: 'Relatórios',
              tooltip: 'Relatórios',
            ),
          ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
