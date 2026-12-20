import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/providers.dart';
import 'features/history/data/local_history_store.dart';
import 'features/queue/data/file_offline_queue_store.dart';
import 'features/settings/data/settings_repository_impl.dart';
import 'features/weather/data/geolocator_location_service.dart';
import 'features/weather/presentation/weather_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await SettingsRepositoryImpl.open();
  final localHistory = await LocalHistoryStore.open();
  final offlineQueue = await FileOfflineQueueStore.open();
  runApp(
    ProviderScope(
      overrides: [
        settingsRepositoryProvider.overrideWithValue(settings),
        localHistoryStoreProvider.overrideWithValue(localHistory),
        offlineQueueRepositoryProvider.overrideWithValue(offlineQueue),
        locationServiceProvider.overrideWithValue(const GeolocatorLocationService()),
      ],
      child: const AgroVisionApp(),
    ),
  );
}
