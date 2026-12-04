import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kuanto_app/features/vaults/models/vault_models.dart';
import 'package:kuanto_app/features/vaults/repository/vaults_repository.dart';

final vaultsListProvider = FutureProvider<List<Vault>>((ref) async {
  return ref.watch(vaultsRepositoryProvider).listVaults();
});

final vaultDetailProvider =
    FutureProvider.family<Vault, String>((ref, vaultId) async {
  return ref.watch(vaultsRepositoryProvider).getVaultDetail(vaultId);
});
