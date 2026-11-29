import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gastos_app/features/tags/models/tag_models.dart';
import 'package:gastos_app/features/tags/repository/tags_repository.dart';

export 'package:gastos_app/features/tags/repository/tags_repository.dart'
    show tagsRepositoryProvider;

/// Tags ativas (nao arquivadas), com operacoes de CRUD.
final tagsProvider =
    StateNotifierProvider<TagsNotifier, AsyncValue<List<TagModel>>>((ref) {
  return TagsNotifier(ref.watch(tagsRepositoryProvider));
});

class TagsNotifier extends StateNotifier<AsyncValue<List<TagModel>>> {
  TagsNotifier(this._repository) : super(const AsyncValue.loading()) {
    _load();
  }

  final TagsRepository _repository;

  Future<void> _load() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(_repository.getTags);
  }

  Future<void> refresh() => _load();

  Future<TagModel> create({
    required String name,
    String? id,
    String? userId,
    int color = 0xFF2D9CDB,
    String icon = 'sell',
    String kind = 'tag',
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final tag = await _repository.createTag(
      id: id,
      userId: userId,
      name: name,
      color: color,
      icon: icon,
      kind: kind,
      startDate: startDate,
      endDate: endDate,
    );
    await _load();
    return tag;
  }

  Future<void> update(TagModel tag) async {
    await _repository.updateTag(tag);
    await _load();
  }

  Future<void> setArchived(String id, {required bool archived}) async {
    await _repository.setArchived(id, archived: archived);
    await _load();
  }

  Future<void> delete(String id) async {
    await _repository.deleteTag(id);
    await _load();
  }
}

/// Todas as tags, incluindo as arquivadas.
final allTagsProvider = FutureProvider<List<TagModel>>((ref) async {
  ref.watch(tagsProvider);
  return ref.watch(tagsRepositoryProvider).getTags(includeArchived: true);
});

/// Totais agregados por tag ativa.
final tagSummariesProvider = FutureProvider<List<TagSummary>>((ref) async {
  ref.watch(tagsProvider);
  return ref.watch(tagsRepositoryProvider).getTagSummaries();
});

/// Totais agregados incluindo as tags arquivadas.
final tagSummariesIncludingArchivedProvider =
    FutureProvider<List<TagSummary>>((ref) async {
  ref.watch(tagsProvider);
  return ref
      .watch(tagsRepositoryProvider)
      .getTagSummaries(includeArchived: true);
});
