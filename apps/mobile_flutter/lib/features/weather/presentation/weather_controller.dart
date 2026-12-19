import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../diagnosis/domain/diagnosis.dart';
import '../data/server_weather_repository.dart';
import '../domain/weather_risk.dart';

class WeatherEnabledController extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle(bool value) => state = value;
}

final weatherEnabledProvider = NotifierProvider<WeatherEnabledController, bool>(
  WeatherEnabledController.new,
);

final locationServiceProvider = Provider<LocationService>(
  (ref) => throw UnimplementedError('locationServiceProvider must be overridden'),
);

final weatherRepositoryProvider = Provider<WeatherRepository>(
  (ref) => ServerWeatherRepository(ref.watch(apiClientProvider)),
);

class WeatherController extends AsyncNotifier<WeatherRisk?> {
  @override
  WeatherRisk? build() => null;

  Future<void> refresh() async {
    final enabled = ref.read(weatherEnabledProvider);
    final mode = ref.read(modeControllerProvider);
    if (!enabled || mode != DiagnosisMode.server) {
      state = const AsyncData(null);
      return;
    }
    final selected = ref.read(selectedCropProvider);
    final cropId = selected == null || selected == 'auto'
        ? ref.read(diagnosisControllerProvider).value?.best?.cropId
        : selected;
    if (cropId == null) {
      state = const AsyncData(null);
      return;
    }

    state = const AsyncLoading();
    final manual = ref.read(settingsRepositoryProvider).weatherPoint;
    final point = manual == null
        ? await ref.read(locationServiceProvider).current()
        : GeoPoint(manual.lat, manual.lon);
    if (point == null) {
      state = const AsyncData(null);
      return;
    }
    final result = await ref.read(weatherRepositoryProvider).risk(
          lat: point.lat,
          lon: point.lon,
          cropId: cropId,
        );
    state = result.fold(
      (risk) => AsyncData(risk),
      (failure) => AsyncError(failure, StackTrace.current),
    );
  }

  void clear() => state = const AsyncData(null);

  Future<void> setManualPoint(double lat, double lon) async {
    await ref.read(settingsRepositoryProvider).saveWeatherPoint(lat, lon);
    await refresh();
  }
}

final weatherControllerProvider =
    AsyncNotifierProvider<WeatherController, WeatherRisk?>(WeatherController.new);
