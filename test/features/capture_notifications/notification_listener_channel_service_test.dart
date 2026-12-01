import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gastos_app/features/capture_notifications/models/captured_transaction_model.dart';
import 'package:gastos_app/features/capture_notifications/services/notification_listener_channel_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ParsedBankNotification.fromMap aceita timestampMs e capturedAt', () {
    final fromTs = ParsedBankNotification.fromMap({
      'packageName': 'com.nu.production',
      'title': 'Compra no crédito aprovada',
      'text': 'Compra de R\$ 42,90 em PADARIA CENTRAL',
      'timestampMs': 1700000000000,
    });
    expect(fromTs.packageName, 'com.nu.production');
    expect(fromTs.capturedAt.millisecondsSinceEpoch, 1700000000000);

    final fromCapturedAt = ParsedBankNotification.fromMap({
      'packageName': 'br.com.intermedium',
      'title': 'Pix recebido',
      'text': 'Você recebeu R\$ 100,00',
      'capturedAt': 1700000123000,
    });
    expect(fromCapturedAt.packageName, 'br.com.intermedium');
    expect(fromCapturedAt.capturedAt.millisecondsSinceEpoch, 1700000123000);
  });

  test('NotificationListenerChannelService faz fallback gracioso fora do Android', () async {
    const channel = MethodChannel('com.kuanto.gastos/notifications_listener_test');
    final service = NotificationListenerChannelService(methodChannel: channel);

    expect(await service.isEnabled(), isFalse);
    expect(await service.openSettings(), isFalse);
    expect(await service.consumePendingNotifications(), isEmpty);
  });
}
