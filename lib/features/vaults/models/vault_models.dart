import 'dart:math' as math;

enum VaultPeriodType {
  monthly('monthly', 'Mensal'),
  yearly('yearly', 'Anual'),
  flexible('flexible', 'Período livre');

  const VaultPeriodType(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static VaultPeriodType fromApi(String? raw) {
    switch (raw?.toLowerCase()) {
      case 'monthly':
        return VaultPeriodType.monthly;
      case 'yearly':
        return VaultPeriodType.yearly;
      default:
        return VaultPeriodType.flexible;
    }
  }
}

class VaultContributor {
  const VaultContributor({
    required this.userId,
    required this.username,
    required this.totalDeposited,
    required this.totalWithdrawn,
    required this.netAmount,
    required this.percentage,
  });

  final String userId;
  final String username;
  final double totalDeposited;
  final double totalWithdrawn;
  final double netAmount;
  final double percentage;

  factory VaultContributor.fromJson(Map<String, dynamic> json) {
    return VaultContributor(
      userId: json['userId']?.toString() ?? '',
      username: json['username']?.toString() ?? 'Participante',
      totalDeposited: _toDouble(json['totalDeposited']),
      totalWithdrawn: _toDouble(json['totalWithdrawn']),
      netAmount: _toDouble(json['netAmount']),
      percentage: _toDouble(json['percentage']),
    );
  }

  Map<String, dynamic> toJson() => {
        'userId': userId,
        'username': username,
        'totalDeposited': totalDeposited,
        'totalWithdrawn': totalWithdrawn,
        'netAmount': netAmount,
        'percentage': percentage,
      };
}

class VaultEntry {
  const VaultEntry({
    required this.id,
    required this.vaultId,
    required this.userId,
    required this.username,
    required this.amount,
    required this.entryType,
    this.note,
    required this.date,
    this.createdAt,
  });

  final String id;
  final String vaultId;
  final String userId;
  final String username;
  final double amount;

  /// 'deposit' | 'withdrawal'
  final String entryType;
  final String? note;
  final DateTime date;
  final DateTime? createdAt;

  bool get isWithdrawal => entryType == 'withdrawal';
  bool get isDeposit => !isWithdrawal;

  factory VaultEntry.fromJson(Map<String, dynamic> json) {
    return VaultEntry(
      id: json['id']?.toString() ?? '',
      vaultId: json['vaultId']?.toString() ?? '',
      userId: json['userId']?.toString() ?? '',
      username: json['username']?.toString() ?? 'Participante',
      amount: _toDouble(json['amount']),
      entryType: json['entryType']?.toString() ?? 'deposit',
      note: json['note']?.toString(),
      date: DateTime.tryParse(json['date']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
      createdAt:
          DateTime.tryParse(json['createdAt']?.toString() ?? '')?.toLocal(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'vaultId': vaultId,
        'userId': userId,
        'username': username,
        'amount': amount,
        'entryType': entryType,
        'note': note,
        'date': date.toUtc().toIso8601String(),
        'createdAt': createdAt?.toUtc().toIso8601String(),
      };
}

class Vault {
  const Vault({
    required this.id,
    required this.isShared,
    required this.createdBy,
    required this.name,
    this.description,
    this.periodType = VaultPeriodType.flexible,
    this.targetAmount,
    this.monthlyTarget,
    this.targetDate,
    this.color = 0xFF2D9CDB,
    this.icon = 'savings',
    this.isArchived = false,
    this.totalSaved = 0.0,
    this.entriesCount = 0,
    this.firstEntryDate,
    this.lastEntryDate,
    this.contributors = const [],
    this.entries = const [],
    this.averageMonthlyPace,
    this.estimatedMonthsToTarget,
    this.estimatedDaysToTarget,
    this.estimatedCompletionDate,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final bool isShared;
  final String createdBy;
  final String name;
  final String? description;
  final VaultPeriodType periodType;
  final double? targetAmount;
  final double? monthlyTarget;
  final DateTime? targetDate;
  final int color;
  final String icon;
  final bool isArchived;
  final double totalSaved;
  final int entriesCount;
  final DateTime? firstEntryDate;
  final DateTime? lastEntryDate;
  final List<VaultContributor> contributors;
  final List<VaultEntry> entries;
  final double? averageMonthlyPace;
  final double? estimatedMonthsToTarget;
  final int? estimatedDaysToTarget;
  final DateTime? estimatedCompletionDate;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get hasTarget => targetAmount != null && targetAmount! > 0;

  double get progress {
    if (!hasTarget) return 0.0;
    return (totalSaved / targetAmount!).clamp(0.0, 1.0);
  }

  double get remainingAmount {
    if (!hasTarget) return 0.0;
    return math.max(0.0, targetAmount! - totalSaved);
  }

  bool get isCompleted => hasTarget && totalSaved >= targetAmount!;

  /// Texto amigável com a estimativa de quanto tempo falta até a meta.
  String get formattedEstimation {
    if (!hasTarget) return 'Sem meta definida';
    if (isCompleted) return 'Meta atingida!';
    final days = estimatedDaysToTarget;
    if (days == null) {
      return 'Faça um aporte ou defina uma meta mensal para estimar';
    }
    if (days <= 0) return 'Meta atingida!';
    if (days < 30) {
      return days == 1 ? '~1 dia restante' : '~$days dias restantes';
    }
    final totalMonths = (days / 30.4375).round();
    if (totalMonths < 12) {
      return totalMonths == 1 ? '~1 mês' : '~$totalMonths meses';
    }
    final years = totalMonths ~/ 12;
    final remMonths = totalMonths % 12;
    final yLabel = years == 1 ? '1 ano' : '$years anos';
    if (remMonths == 0) return '~$yLabel';
    final mLabel = remMonths == 1 ? '1 mês' : '$remMonths meses';
    return '~$yLabel e $mLabel';
  }

  /// Calcula uma estimativa local pura (útil para testes e preview instantâneo).
  static ({double? pace, double? months, int? days, DateTime? completionDate})
      estimateTimeToTarget({
    required double totalSaved,
    required double? targetAmount,
    double? monthlyTarget,
    DateTime? firstEntryDate,
    DateTime? now,
  }) {
    final refNow = (now ?? DateTime.now()).toUtc();
    double? pace;
    if (totalSaved > 0 && firstEntryDate != null) {
      final elapsedDays =
          math.max(1, refNow.difference(firstEntryDate.toUtc()).inDays);
      pace =
          elapsedDays >= 28 ? totalSaved / (elapsedDays / 30.4375) : totalSaved;
    }
    if ((pace == null || pace <= 0) &&
        monthlyTarget != null &&
        monthlyTarget > 0) {
      pace = monthlyTarget;
    }

    if (targetAmount == null || targetAmount <= 0) {
      return (pace: pace, months: null, days: null, completionDate: null);
    }
    final remaining = targetAmount - totalSaved;
    if (remaining <= 0) {
      return (pace: pace, months: 0.0, days: 0, completionDate: refNow);
    }
    if (pace == null || pace <= 0) {
      return (pace: null, months: null, days: null, completionDate: null);
    }
    final months = remaining / pace;
    final days = (months * 30.4375).ceil();
    return (
      pace: pace,
      months: months,
      days: days,
      completionDate: refNow.add(Duration(days: days)),
    );
  }

  factory Vault.fromJson(Map<String, dynamic> json) {
    final rawContributors = json['contributors'] as List? ?? const [];
    final rawEntries = json['entries'] as List? ?? const [];

    return Vault(
      id: json['id']?.toString() ?? '',
      isShared: json['isShared'] as bool? ?? false,
      createdBy: json['createdBy']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      description: json['description']?.toString(),
      periodType: VaultPeriodType.fromApi(json['periodType']?.toString()),
      targetAmount: _toNullableDouble(json['targetAmount']),
      monthlyTarget: _toNullableDouble(json['monthlyTarget']),
      targetDate:
          DateTime.tryParse(json['targetDate']?.toString() ?? '')?.toLocal(),
      color: (json['color'] is num)
          ? (json['color'] as num).toInt()
          : 0xFF2D9CDB,
      icon: json['icon']?.toString() ?? 'savings',
      isArchived: json['isArchived'] as bool? ?? false,
      totalSaved: _toDouble(json['totalSaved']),
      entriesCount: (json['entriesCount'] is num)
          ? (json['entriesCount'] as num).toInt()
          : rawEntries.length,
      firstEntryDate: DateTime.tryParse(
        json['firstEntryDate']?.toString() ?? '',
      )?.toLocal(),
      lastEntryDate: DateTime.tryParse(
        json['lastEntryDate']?.toString() ?? '',
      )?.toLocal(),
      contributors: [
        for (final c in rawContributors)
          if (c is Map) VaultContributor.fromJson(Map<String, dynamic>.from(c)),
      ],
      entries: [
        for (final e in rawEntries)
          if (e is Map) VaultEntry.fromJson(Map<String, dynamic>.from(e)),
      ],
      averageMonthlyPace: _toNullableDouble(json['averageMonthlyPace']),
      estimatedMonthsToTarget:
          _toNullableDouble(json['estimatedMonthsToTarget']),
      estimatedDaysToTarget: (json['estimatedDaysToTarget'] is num)
          ? (json['estimatedDaysToTarget'] as num).toInt()
          : null,
      estimatedCompletionDate: DateTime.tryParse(
        json['estimatedCompletionDate']?.toString() ?? '',
      )?.toLocal(),
      createdAt:
          DateTime.tryParse(json['createdAt']?.toString() ?? '')?.toLocal(),
      updatedAt:
          DateTime.tryParse(json['updatedAt']?.toString() ?? '')?.toLocal(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'isShared': isShared,
        'createdBy': createdBy,
        'name': name,
        'description': description,
        'periodType': periodType.apiValue,
        'targetAmount': targetAmount,
        'monthlyTarget': monthlyTarget,
        'targetDate': targetDate?.toUtc().toIso8601String(),
        'color': color,
        'icon': icon,
        'isArchived': isArchived,
        'totalSaved': totalSaved,
        'entriesCount': entriesCount,
        'firstEntryDate': firstEntryDate?.toUtc().toIso8601String(),
        'lastEntryDate': lastEntryDate?.toUtc().toIso8601String(),
        'contributors': [for (final c in contributors) c.toJson()],
        'entries': [for (final e in entries) e.toJson()],
        'averageMonthlyPace': averageMonthlyPace,
        'estimatedMonthsToTarget': estimatedMonthsToTarget,
        'estimatedDaysToTarget': estimatedDaysToTarget,
        'estimatedCompletionDate':
            estimatedCompletionDate?.toUtc().toIso8601String(),
        'createdAt': createdAt?.toUtc().toIso8601String(),
        'updatedAt': updatedAt?.toUtc().toIso8601String(),
      };
}

double _toDouble(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0.0;
}

double? _toNullableDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString());
}
