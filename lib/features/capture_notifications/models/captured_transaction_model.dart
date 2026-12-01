import 'package:flutter/foundation.dart';

/// Representação imutável de uma notificação bancária bruta vinda do Android.
@immutable
class ParsedBankNotification {
  const ParsedBankNotification({
    required this.packageName,
    required this.title,
    required this.text,
    required this.capturedAt,
  });

  final String packageName;
  final String title;
  final String text;
  final DateTime capturedAt;

  factory ParsedBankNotification.fromMap(Map<dynamic, dynamic> map) {
    final rawTimestamp = map['timestampMs'] ?? map['capturedAt'];
    return ParsedBankNotification(
      packageName: (map['packageName'] as String?) ?? '',
      title: (map['title'] as String?) ?? '',
      text: (map['text'] as String?) ?? '',
      capturedAt: rawTimestamp is num
          ? DateTime.fromMillisecondsSinceEpoch(rawTimestamp.toInt())
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'packageName': packageName,
      'title': title,
      'text': text,
      'capturedAt': capturedAt.millisecondsSinceEpoch,
    };
  }
}

/// Transação já parseada e pronta para ser persistida como rascunho.
@immutable
class CapturedTransaction {
  const CapturedTransaction({
    required this.id,
    required this.source,
    required this.packageName,
    required this.bankName,
    required this.amount,
    required this.description,
    required this.isExpense,
    this.paymentMethod,
    required this.capturedAt,
    required this.transactionDate,
    required this.rawTitle,
    required this.rawText,
    required this.fingerprint,
    this.status = 'pending',
    this.suggestedCategoryId,
  });

  final String id;
  final String source;
  final String packageName;
  final String bankName;
  final double amount;
  final String description;
  final bool isExpense;
  final String? paymentMethod;
  final DateTime capturedAt;
  final DateTime transactionDate;
  final String rawTitle;
  final String rawText;
  final String fingerprint;
  final String status;
  final String? suggestedCategoryId;

  CapturedTransaction copyWith({
    String? id,
    String? source,
    String? packageName,
    String? bankName,
    double? amount,
    String? description,
    bool? isExpense,
    String? paymentMethod,
    DateTime? capturedAt,
    DateTime? transactionDate,
    String? rawTitle,
    String? rawText,
    String? fingerprint,
    String? status,
    String? suggestedCategoryId,
  }) {
    return CapturedTransaction(
      id: id ?? this.id,
      source: source ?? this.source,
      packageName: packageName ?? this.packageName,
      bankName: bankName ?? this.bankName,
      amount: amount ?? this.amount,
      description: description ?? this.description,
      isExpense: isExpense ?? this.isExpense,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      capturedAt: capturedAt ?? this.capturedAt,
      transactionDate: transactionDate ?? this.transactionDate,
      rawTitle: rawTitle ?? this.rawTitle,
      rawText: rawText ?? this.rawText,
      fingerprint: fingerprint ?? this.fingerprint,
      status: status ?? this.status,
      suggestedCategoryId: suggestedCategoryId ?? this.suggestedCategoryId,
    );
  }
}
