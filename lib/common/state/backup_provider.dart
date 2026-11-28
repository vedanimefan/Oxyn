import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:oxyn/common/state/database_provider.dart';
import 'package:oxyn/common/state/storage_provider.dart';
import 'package:oxyn/core/services/backup_service.dart';

final backupServiceProvider = Provider<BackupService>((ref) {
  final isar = ref.watch(databaseProvider);
  final prefs = ref.watch(sharedPreferencesProvider);
  return BackupService(isar, prefs);
});
