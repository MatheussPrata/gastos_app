import 'package:freezed_annotation/freezed_annotation.dart';

part 'tag_models.freezed.dart';
part 'tag_models.g.dart';

/// Tag, centro de custo ou viagem.
@freezed
class TagModel with _$TagModel {
  const factory TagModel({
    required String id,
    required String userId,
    required String name,
    required DateTime createdAt,
    required DateTime updatedAt,
    @Default(0xFF2D9CDB) int color,
    @Default('sell') String icon,

    /// 'tag' | 'cost_center' | 'trip'
    @Default('tag') String kind,
    DateTime? startDate,
    DateTime? endDate,
    @Default(false) bool isArchived,
    @Default(false) bool isSynced,
  }) = _TagModel;

  factory TagModel.fromJson(Map<String, dynamic> json) =>
      _$TagModelFromJson(json);
}

/// Totais agregados de uma tag.
@freezed
class TagSummary with _$TagSummary {
  const factory TagSummary({
    required TagModel tag,
    @Default(0.0) double totalExpenses,
    @Default(0.0) double totalIncome,
    @Default(0.0) double balance,
    @Default(0) int transactionCount,
    String? topCategoryName,
    DateTime? lastTransactionDate,
  }) = _TagSummary;

  factory TagSummary.fromJson(Map<String, dynamic> json) =>
      _$TagSummaryFromJson(json);
}
