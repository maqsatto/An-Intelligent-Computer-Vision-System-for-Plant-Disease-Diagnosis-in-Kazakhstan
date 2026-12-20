import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config/api_origin.dart';
import '../core/config/app_config.dart';
import '../core/error/failure.dart';
import '../core/http/api_client.dart';
import '../features/auth/data/auth_repository_impl.dart';
import '../features/auth/domain/auth_repository.dart';
import '../features/auth/domain/sign_in.dart';
import '../features/catalog/data/bundled_catalog_repository.dart';
import '../features/catalog/data/server_catalog_repository.dart';
import '../features/catalog/domain/catalog_repository.dart';
import '../features/catalog/domain/crop.dart';
import '../features/catalog/domain/load_catalog.dart';
import '../features/diagnosis/data/ondevice/ondevice_diagnosis_repository.dart';
import '../features/diagnosis/data/server/server_diagnosis_repository.dart';
import '../features/diagnosis/data/server/server_feedback_repository.dart';
import '../features/diagnosis/domain/diagnose_leaf.dart';
import '../features/diagnosis/domain/diagnosis.dart';
import '../features/diagnosis/domain/feedback_repository.dart';
import '../features/history/data/local_history_store.dart';
import '../features/history/data/server_history_repository.dart';
import '../features/history/domain/history_repository.dart';
import '../features/model/data/server_model_repository.dart';
import '../features/model/domain/model_repository.dart';
import '../features/queue/domain/offline_queue_repository.dart';
import '../features/queue/domain/pending_scan.dart';
import '../features/queue/domain/sync_queue.dart';
import '../features/settings/domain/settings_repository.dart';

final configProvider = Provider<AppConfig>((ref) => AppConfig.fromEnvironment());

class ApiOriginController extends Notifier<String> {
  @override
  String build() =>
      ref.watch(settingsRepositoryProvider).initialApiOrigin ?? ref.watch(configProvider).apiOrigin;

  Future<bool> setOrigin(String raw) async {
    final normalized = normalizeApiOrigin(raw);
    if (normalized == null) return false;
    state = normalized;
    await ref.read(settingsRepositoryProvider).saveApiOrigin(normalized);
    return true;
  }
}

final apiOriginProvider = NotifierProvider<ApiOriginController, String>(ApiOriginController.new);

final tokenHolderProvider = Provider<TokenHolder>((ref) => TokenHolder());

final apiClientProvider = Provider<ApiClient>(
  (ref) => ApiClient(
    origin: ref.watch(apiOriginProvider),
    tokenProvider: () => ref.watch(tokenHolderProvider).value,
  ),
);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepositoryImpl(ref.watch(apiClientProvider), ref.watch(tokenHolderProvider)),
);

final signInProvider = Provider<SignIn>((ref) => SignIn(ref.watch(authRepositoryProvider)));

/// Overridden in `main` with the value read from disk before `runApp`.
final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => throw UnimplementedError('settingsRepositoryProvider must be overridden'),
);

final initialModeProvider = Provider<DiagnosisMode>(
  (ref) => ref.watch(settingsRepositoryProvider).initialMode,
);

class ModeController extends Notifier<DiagnosisMode> {
  @override
  DiagnosisMode build() => ref.watch(initialModeProvider);

  Future<void> select(DiagnosisMode mode) async {
    if (state == mode) return;
    state = mode;
    await ref.read(settingsRepositoryProvider).saveMode(mode);
  }
}

final modeControllerProvider = NotifierProvider<ModeController, DiagnosisMode>(ModeController.new);

final serverCatalogRepositoryProvider = Provider<CatalogRepository>(
  (ref) => ServerCatalogRepository(ref.watch(apiClientProvider)),
);

final bundledCatalogRepositoryProvider = Provider<CatalogRepository>(
  (ref) => const BundledCatalogRepository(),
);

final serverConditionsProvider = Provider<ConditionCatalog>(
  (ref) => ServerConditionCatalog(ref.watch(apiClientProvider)),
);

final bundledConditionsProvider = Provider<ConditionCatalog>(
  (ref) => const BundledConditionCatalog(),
);

final loadCatalogProvider = Provider<LoadCatalog>(
  (ref) => LoadCatalog(ref.watch(serverCatalogRepositoryProvider)),
);

class CatalogController extends AsyncNotifier<List<Crop>> {
  @override
  Future<List<Crop>> build() async {
    final mode = ref.watch(modeControllerProvider);
    final repository = mode == DiagnosisMode.server
        ? ref.watch(serverCatalogRepositoryProvider)
        : ref.watch(bundledCatalogRepositoryProvider);
    final result = await repository.load(bundled: mode == DiagnosisMode.onDevice);
    return result.fold((crops) => crops, (failure) => throw failure);
  }
}

final catalogControllerProvider =
    AsyncNotifierProvider<CatalogController, List<Crop>>(CatalogController.new);

class SelectedCropController extends Notifier<String?> {
  @override
  String? build() {
    final crops = ref.watch(catalogControllerProvider).value ?? const <Crop>[];
    final mode = ref.watch(modeControllerProvider);
    if (crops.isEmpty) return null;
    if (mode == DiagnosisMode.server) {
      final auto = crops.where((crop) => crop.isAuto && crop.canAssess);
      if (auto.isNotEmpty) return auto.first.id;
      final supported = crops.where((crop) => crop.supportsAnalysis);
      return supported.isEmpty ? crops.first.id : supported.first.id;
    }
    final supported = crops.where((crop) => crop.classes.isNotEmpty);
    return supported.isEmpty ? crops.first.id : supported.first.id;
  }

  void select(String cropId) => state = cropId;
}

final selectedCropProvider = NotifierProvider<SelectedCropController, String?>(
  SelectedCropController.new,
);

final serverDiagnosisRepositoryProvider = Provider<DiagnosisRepository>(
  (ref) => ServerDiagnosisRepository(
    ref.watch(apiClientProvider),
    ref.watch(serverConditionsProvider),
  ),
);

final diagnoseLeafProvider = Provider<DiagnoseLeaf>(
  (ref) => DiagnoseLeaf(
    server: ref.watch(serverDiagnosisRepositoryProvider),
    onDevice: OnDeviceDiagnosisRepository(
      ref.watch(bundledCatalogRepositoryProvider),
      ref.watch(bundledConditionsProvider),
    ),
  ),
);

final offlineQueueRepositoryProvider = Provider<OfflineQueueRepository>(
  (ref) => throw UnimplementedError('offlineQueueRepositoryProvider must be overridden'),
);

final syncQueueProvider = Provider<SyncQueue>(
  (ref) => SyncQueue(
    queue: ref.watch(offlineQueueRepositoryProvider),
    server: ref.watch(serverDiagnosisRepositoryProvider),
  ),
);

class QueueController extends AsyncNotifier<List<PendingScan>> {
  bool _syncing = false;

  @override
  Future<List<PendingScan>> build() => ref.watch(offlineQueueRepositoryProvider).list();

  Future<void> refresh() async {
    state = AsyncData(await ref.read(offlineQueueRepositoryProvider).list());
  }

  /// Sends queued photos; returns how many were delivered. Never throws.
  Future<int> syncNow() async {
    if (_syncing) return 0;
    final items = state.value ?? const <PendingScan>[];
    if (items.isEmpty) return 0;
    _syncing = true;
    try {
      final result = await ref.read(syncQueueProvider)();
      await refresh();
      return result.sent;
    } on Exception {
      await refresh();
      return 0;
    } finally {
      _syncing = false;
    }
  }
}

final queueControllerProvider =
    AsyncNotifierProvider<QueueController, List<PendingScan>>(QueueController.new);

final modelRepositoryProvider = Provider<ModelRepository>(
  (ref) => ServerModelRepository(ref.watch(apiClientProvider)),
);

final feedbackRepositoryProvider = Provider<FeedbackRepository>(
  (ref) => ServerFeedbackRepository(ref.watch(apiClientProvider)),
);

final localHistoryStoreProvider = Provider<LocalHistoryStore>(
  (ref) => throw UnimplementedError('localHistoryStoreProvider must be overridden'),
);

final historyRepositoryProvider = Provider<HistoryRepository>((ref) {
  final mode = ref.watch(modeControllerProvider);
  return mode == DiagnosisMode.server
      ? ServerHistoryRepository(ref.watch(apiClientProvider))
      : ref.watch(localHistoryStoreProvider);
});

class DiagnosisController extends AsyncNotifier<Diagnosis?> {
  @override
  Diagnosis? build() => null;

  Future<Diagnosis?> analyze(LeafPhoto photo) async {
    state = const AsyncLoading();
    final mode = ref.read(modeControllerProvider);
    final cropId = ref.read(selectedCropProvider);
    final result = await ref.read(diagnoseLeafProvider)(
      photo: photo,
      mode: mode,
      cropId: cropId,
    );
    final diagnosis = result.fold((value) => value, (failure) {
      state = AsyncError(failure, StackTrace.current);
      return null;
    });
    if (diagnosis == null) {
      final failure = result.failureOrNull;
      if (mode == DiagnosisMode.server && (failure is NetworkFailure || failure is TimeoutFailure)) {
        final queue = ref.read(offlineQueueRepositoryProvider);
        await queue.add(image: photo.bytes, cropId: cropId ?? 'auto');
        await ref.read(queueControllerProvider.notifier).refresh();
        final pending = (await queue.list()).length;
        state = AsyncError(QueuedFailure(pending), StackTrace.current);
      }
      return null;
    }

    state = AsyncData(diagnosis);
    final best = diagnosis.best;
    if (mode == DiagnosisMode.onDevice && best != null) {
      await ref.read(localHistoryStoreProvider).add(
            cropId: best.cropId,
            conditionId: best.conditionId,
            probability: best.probability,
            image: photo.bytes,
          );
    }
    return diagnosis;
  }

  void reset() => state = const AsyncData(null);
}

final diagnosisControllerProvider =
    AsyncNotifierProvider<DiagnosisController, Diagnosis?>(DiagnosisController.new);
