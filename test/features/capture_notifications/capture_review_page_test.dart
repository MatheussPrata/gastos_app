import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuanto_app/features/auth/models/auth_models.dart';
import 'package:kuanto_app/features/auth/repository/auth_repository.dart';
import 'package:kuanto_app/features/capture_notifications/models/captured_transaction_model.dart';
import 'package:kuanto_app/features/capture_notifications/provider/captured_transactions_provider.dart';
import 'package:kuanto_app/features/capture_notifications/repository/captured_transactions_repository.dart';
import 'package:kuanto_app/features/capture_notifications/services/bank_notification_parser.dart';
import 'package:kuanto_app/features/capture_notifications/services/share_capture_channel_service.dart';
import 'package:kuanto_app/features/capture_notifications/ui/pages/capture_review_page.dart';
import 'package:kuanto_app/features/categories/repository/categories_repository.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart';
import 'package:kuanto_app/features/transactions/repository/transactions_repository.dart';
import 'package:mocktail/mocktail.dart';

class _MockCapturedTransactionsRepository extends Mock
    implements CapturedTransactionsRepository {}

class _MockShareCaptureChannelService extends Mock
    implements ShareCaptureChannelService {}

class _MockTransactionsRepository extends Mock
    implements TransactionsRepository {}

class _MockCategoriesRepository extends Mock implements CategoriesRepository {}

class _MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(
      Transaction(
        id: '',
        userId: '',
        amount: 0,
        description: '',
        date: DateTime(2026, 1, 1),
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      ),
    );
    registerFallbackValue(
      CapturedTransaction(
        id: '',
        source: 'share',
        packageName: '',
        bankName: '',
        amount: 0,
        description: '',
        isExpense: true,
        capturedAt: DateTime(2026, 1, 1),
        transactionDate: DateTime(2026, 1, 1),
        rawTitle: '',
        rawText: '',
        fingerprint: '',
      ),
    );
  });

  final user = User(
    id: 'user-1',
    email: 'teste@example.com',
    username: 'Teste',
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );

  final capture = CapturedTransaction(
    id: 'cap-1',
    source: 'share',
    packageName: '',
    bankName: 'Nubank',
    amount: 45.9,
    description: 'Padaria Central',
    isExpense: true,
    paymentMethod: PaymentMethods.creditCard,
    capturedAt: DateTime(2026, 11, 29),
    transactionDate: DateTime(2026, 11, 29),
    rawTitle: 'Comprovante de transferência Pix',
    rawText: 'Compra de R\$ 45,90',
    fingerprint: 'fp-1',
  );

  late _MockCapturedTransactionsRepository capturedRepo;
  late _MockShareCaptureChannelService channelService;
  late _MockTransactionsRepository txRepo;
  late _MockCategoriesRepository categoriesRepo;
  late _MockAuthRepository authRepo;

  setUp(() {
    capturedRepo = _MockCapturedTransactionsRepository();
    channelService = _MockShareCaptureChannelService();
    txRepo = _MockTransactionsRepository();
    categoriesRepo = _MockCategoriesRepository();
    authRepo = _MockAuthRepository();

    when(() => channelService.onSharedContent).thenAnswer(
      (_) => const Stream<SharedContentPayload>.empty(),
    );
    when(channelService.consumeInitialSharedContent).thenAnswer(
      (_) async => null,
    );

    when(capturedRepo.watchPending).thenAnswer(
      (_) => Stream.value([capture]),
    );
    when(capturedRepo.watchPendingCount).thenAnswer(
      (_) => Stream.value(1),
    );
    when(() => capturedRepo.insertIfNew(any())).thenAnswer(
      (invocation) async => invocation.positionalArguments.first as CapturedTransaction,
    );
    when(() => capturedRepo.markConfirmed(any()))
        .thenAnswer((_) async {});
    when(() => capturedRepo.markDiscarded(any()))
        .thenAnswer((_) async {});

    when(() => txRepo.getTransactions(limit: any(named: 'limit')))
        .thenAnswer((_) async => []);
    when(() => txRepo.createTransaction(any())).thenAnswer(
      (invocation) async => [invocation.positionalArguments.first as Transaction],
    );

    when(categoriesRepo.getCategories).thenAnswer((_) async => []);

    when(authRepo.isLoggedIn).thenAnswer((_) async => true);
    when(authRepo.isGuestMode).thenAnswer((_) async => false);
    when(authRepo.getStoredUser).thenAnswer((_) async => user);
    when(authRepo.refreshToken).thenAnswer((_) async => true);
  });

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          capturedTransactionsRepositoryProvider
              .overrideWithValue(capturedRepo),
          shareCaptureChannelServiceProvider.overrideWithValue(channelService),
          bankNotificationParserProvider.overrideWithValue(
            const BankNotificationParser(),
          ),
          transactionsRepositoryProvider.overrideWithValue(txRepo),
          categoriesRepositoryProvider.overrideWithValue(categoriesRepo),
          authRepositoryProvider.overrideWithValue(authRepo),
        ],
        child: const MaterialApp(
          home: CaptureReviewPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('CaptureReviewPage', () {
    testWidgets('lista comprovante pendente', (tester) async {
      await pumpPage(tester);

      expect(find.text('Comprovantes compartilhados'), findsOneWidget);
      expect(find.text('Padaria Central'), findsOneWidget);
      expect(find.text('Nubank'), findsOneWidget);
      expect(find.text('Confirmar'), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
      expect(find.byIcon(Icons.delete_outline), findsOneWidget);
    });

    testWidgets('confirma em 1 toque', (tester) async {
      await pumpPage(tester);

      await tester.tap(find.text('Confirmar'));
      await tester.pumpAndSettle();

      verify(() => txRepo.createTransaction(any())).called(1);
      verify(() => capturedRepo.markConfirmed('cap-1')).called(1);
    });

    testWidgets('descarta comprovante após confirmação', (tester) async {
      await pumpPage(tester);

      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();

      expect(find.text('Descartar comprovante?'), findsOneWidget);
      await tester.tap(find.widgetWithText(ElevatedButton, 'Descartar'));
      await tester.pumpAndSettle();

      verify(() => capturedRepo.markDiscarded('cap-1')).called(1);
    });

    testWidgets('colar comprovante cria rascunho', (tester) async {
      await pumpPage(tester);

      await tester.tap(find.text('Colar comprovante'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);

      final pasted =
          'Comprovante de transferência Pix\nValor: R\$ 125,50\nDestinatário: Padaria Central';
      await tester.enterText(find.byType(TextField), pasted);
      await tester.pump();

      await tester.tap(find.widgetWithText(ElevatedButton, 'Criar rascunho'));
      await tester.pumpAndSettle();

      verify(() => capturedRepo.insertIfNew(any(that: isA<CapturedTransaction>())))
          .called(1);
      expect(find.text('Rascunho criado: Padaria Central'), findsOneWidget);
    });

    testWidgets('colar texto sem valor mostra aviso', (tester) async {
      await pumpPage(tester);

      await tester.tap(find.text('Colar comprovante'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Apenas um texto qualquer');
      await tester.pump();

      await tester.tap(find.widgetWithText(ElevatedButton, 'Criar rascunho'));
      await tester.pumpAndSettle();

      verifyNever(() => capturedRepo.insertIfNew(any()));
      expect(
        find.text('Não foi possível identificar dados no comprovante.'),
        findsOneWidget,
      );
    });
  });
}
