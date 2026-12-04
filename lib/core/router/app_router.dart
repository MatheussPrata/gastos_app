import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kuanto_app/features/auth/provider/auth_provider.dart';
import 'package:kuanto_app/features/auth/ui/pages/forgot_password_page.dart';
import 'package:kuanto_app/features/auth/ui/pages/login_page.dart';
import 'package:kuanto_app/features/auth/ui/pages/register_page.dart';
import 'package:kuanto_app/features/auth/ui/pages/reset_password_page.dart';
import 'package:kuanto_app/features/capture_notifications/models/captured_transaction_model.dart';
import 'package:kuanto_app/features/capture_notifications/ui/pages/capture_review_page.dart';
import 'package:kuanto_app/features/categories/ui/pages/categories_page.dart';
import 'package:kuanto_app/features/categories/ui/pages/category_form_page.dart';
import 'package:kuanto_app/features/goals/ui/pages/goals_page.dart';
import 'package:kuanto_app/features/home_widgets/ui/pages/widgets_settings_page.dart';
import 'package:kuanto_app/features/insights/ui/pages/monthly_wrapped_page.dart';
import 'package:kuanto_app/features/navigation/ui/pages/main_shell_page.dart';
import 'package:kuanto_app/features/receipts/models/receipt_models.dart';
import 'package:kuanto_app/features/receipts/ui/pages/receipt_detail_page.dart';
import 'package:kuanto_app/features/receipts/ui/pages/receipt_price_history_page.dart';
import 'package:kuanto_app/features/receipts/ui/pages/receipt_review_page.dart';
import 'package:kuanto_app/features/receipts/ui/pages/receipt_scanner_page.dart';
import 'package:kuanto_app/features/recurring/ui/pages/recurring_form_page.dart';
import 'package:kuanto_app/features/recurring/ui/pages/recurring_page.dart';
import 'package:kuanto_app/features/settings/ui/pages/backup_page.dart';
import 'package:kuanto_app/features/settings/ui/pages/notification_settings_page.dart';
import 'package:kuanto_app/features/sharing/ui/pages/sharing_page.dart';
import 'package:kuanto_app/features/imports/ui/pages/import_statement_page.dart';
import 'package:kuanto_app/features/tags/ui/pages/tags_page.dart';
import 'package:kuanto_app/features/transactions/ui/pages/transaction_form_page.dart';
import 'package:kuanto_app/features/transactions/ui/pages/transactions_page.dart';
import 'package:kuanto_app/features/vaults/ui/pages/vault_detail_page.dart';
import 'package:kuanto_app/features/vaults/ui/pages/vaults_page.dart';

/// Route names for type-safe navigation
class RouteNames {
  static const String login = '/login';
  static const String register = '/register';
  static const String forgotPassword = '/forgot-password';
  static const String resetPassword = '/reset-password';
  static const String dashboard = '/';
  static const String transactions = '/transactions';
  static const String transactionForm = '/transactions/form';
  static const String categories = '/categories';
  static const String categoryForm = '/categories/form';
  static const String tags = '/tags';
  static const String recurring = '/recurring';
  static const String recurringForm = '/recurring/form';
  static const String goals = '/goals';
  static const String monthlyWrapped = '/wrapped';
  static const String sharing = '/sharing';
  static const String vaults = '/vaults';
  static const String notificationSettings = '/settings/notifications';
  static const String backup = '/settings/backup';
  static const String widgetsSettings = '/settings/widgets';
  static const String receiptScanner = '/receipt/scanner';
  static const String receiptReview = '/receipt/review';
  static const String receiptDetail = '/receipt/detail';
  static const String priceHistory = '/price-history';
  static const String imports = '/imports';
  static const String captureReview = '/capture/review';
}

/// GoRouter provider with auth state listening
final appRouterProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authStateProvider);

  return GoRouter(
    initialLocation: RouteNames.dashboard,
    redirect: (context, state) {
      final isLoggedIn = authState.isAuthenticated;
      final isAuthRoute = state.matchedLocation == RouteNames.login ||
          state.matchedLocation == RouteNames.register ||
          state.matchedLocation == RouteNames.forgotPassword ||
          state.matchedLocation == RouteNames.resetPassword;

      // If not logged in and trying to access protected route -> redirect to login
      if (!isLoggedIn && !isAuthRoute) {
        return RouteNames.login;
      }

      // If logged in and on auth route -> redirect to dashboard
      if (isLoggedIn && isAuthRoute) {
        return RouteNames.dashboard;
      }

      return null;
    },
    routes: [
      // Auth routes (public)
      GoRoute(
        path: RouteNames.login,
        builder: (context, state) => const LoginPage(),
      ),
      GoRoute(
        path: RouteNames.register,
        builder: (context, state) => const RegisterPage(),
      ),
      GoRoute(
        path: RouteNames.forgotPassword,
        builder: (context, state) => const ForgotPasswordPage(),
      ),
      GoRoute(
        path: RouteNames.resetPassword,
        builder: (context, state) => const ResetPasswordPage(),
      ),

      // Protected routes (require auth)
      // The main shell owns the four primary tabs and the bottom navigation.
      GoRoute(
        path: RouteNames.dashboard,
        builder: (context, state) => const MainShellPage(),
      ),

      // Secondary screens are pushed on top of the shell so the tab state and
      // scroll positions are preserved when the user comes back.
      GoRoute(
        path: RouteNames.transactions,
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>?;
          return TransactionsPage(
            categoryId: extra?['categoryId'] as String?,
            categoryName: extra?['categoryName'] as String?,
            tagId: extra?['tagId'] as String?,
            tagName: extra?['tagName'] as String?,
          );
        },
        routes: [
          GoRoute(
            path: 'form',
            builder: (context, state) {
              final extra = state.extra as Map<String, dynamic>?;
              return TransactionFormPage(
                transactionId: extra?['id'] as String?,
                isEditing: extra?['isEditing'] as bool? ?? false,
                initialIsExpense: extra?['isExpense'] as bool?,
                capturedTransaction:
                    extra?['capturedTransaction'] as CapturedTransaction?,
              );
            },
          ),
        ],
      ),
      GoRoute(
        path: RouteNames.categories,
        builder: (context, state) => const CategoriesPage(),
        routes: [
          GoRoute(
            path: 'form',
            builder: (context, state) {
              final extra = state.extra as Map<String, dynamic>?;
              return CategoryFormPage(
                categoryId: extra?['id'] as String?,
                isEditing: extra?['isEditing'] as bool? ?? false,
              );
            },
          ),
        ],
      ),
      GoRoute(
        path: RouteNames.tags,
        builder: (context, state) => const TagsPage(),
      ),
      GoRoute(
        path: RouteNames.recurring,
        builder: (context, state) => const RecurringPage(),
        routes: [
          GoRoute(
            path: 'form',
            builder: (context, state) {
              final extra = state.extra as Map<String, dynamic>?;
              return RecurringFormPage(
                recurringId: extra?['id'] as String?,
                isEditing: extra?['isEditing'] as bool? ?? false,
                initialDescription: extra?['description'] as String?,
                initialAmount: (extra?['amount'] as num?)?.toDouble(),
                initialDayOfMonth: (extra?['dayOfMonth'] as num?)?.toInt(),
                initialCategoryId: extra?['categoryId'] as String?,
                initialCreditCardId: extra?['creditCardId'] as String?,
              );
            },
          ),
        ],
      ),

      GoRoute(
        path: RouteNames.goals,
        builder: (context, state) => const GoalsPage(),
      ),

      GoRoute(
        path: RouteNames.monthlyWrapped,
        builder: (context, state) {
          final extra = state.extra;
          final closedMonth = extra is DateTime ? extra : null;
          return MonthlyWrappedPage(initialClosedMonth: closedMonth);
        },
      ),

      GoRoute(
        path: RouteNames.sharing,
        builder: (context, state) => const SharingPage(),
      ),
      GoRoute(
        path: RouteNames.vaults,
        builder: (context, state) => const VaultsPage(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (context, state) {
              final id = state.pathParameters['id'] ?? '';
              return VaultDetailPage(vaultId: id);
            },
          ),
        ],
      ),
      GoRoute(
        path: RouteNames.notificationSettings,
        builder: (context, state) => const NotificationSettingsPage(),
      ),
      GoRoute(
        path: RouteNames.backup,
        builder: (context, state) => const BackupPage(),
      ),
      GoRoute(
        path: RouteNames.widgetsSettings,
        builder: (context, state) => const WidgetsSettingsPage(),
      ),
      GoRoute(
        path: RouteNames.receiptScanner,
        builder: (context, state) => const ReceiptScannerPage(),
      ),
      GoRoute(
        path: RouteNames.receiptReview,
        builder: (context, state) {
          final receipt = state.extra as Receipt;
          return ReceiptReviewPage(initialReceipt: receipt);
        },
      ),
      GoRoute(
        path: RouteNames.receiptDetail,
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>?;
          return ReceiptDetailPage(
            receiptId: extra?['receiptId'] as String?,
            transactionId: extra?['transactionId'] as String?,
          );
        },
      ),
      GoRoute(
        path: RouteNames.priceHistory,
        builder: (context, state) => const ReceiptPriceHistoryPage(),
      ),
      GoRoute(
        path: RouteNames.imports,
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>?;
          return ImportStatementPage(
            initialFilePath: extra?['filePath'] as String?,
            initialFileName: extra?['fileName'] as String?,
          );
        },
      ),
      GoRoute(
        path: RouteNames.captureReview,
        builder: (context, state) => const CaptureReviewPage(),
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            const Text('Página não encontrada'),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => context.go(RouteNames.dashboard),
              child: const Text('Voltar ao Início'),
            ),
          ],
        ),
      ),
    ),
  );
});
