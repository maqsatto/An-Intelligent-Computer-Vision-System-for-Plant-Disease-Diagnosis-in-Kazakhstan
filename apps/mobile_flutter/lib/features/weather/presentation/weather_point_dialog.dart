import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import 'weather_controller.dart';

Future<void> showWeatherPointDialog(BuildContext context) => showDialog<void>(
      context: context,
      builder: (_) => const WeatherPointDialog(),
    );

/// Manual coordinates for the weather layer; the emulator has no GPS fix.
class WeatherPointDialog extends ConsumerStatefulWidget {
  const WeatherPointDialog({super.key});

  @override
  ConsumerState<WeatherPointDialog> createState() => _WeatherPointDialogState();
}

class _WeatherPointDialogState extends ConsumerState<WeatherPointDialog> {
  late final TextEditingController _lat;
  late final TextEditingController _lon;
  String? _error;

  @override
  void initState() {
    super.initState();
    final saved = ref.read(settingsRepositoryProvider).weatherPoint;
    _lat = TextEditingController(text: (saved?.lat ?? 43.24).toString());
    _lon = TextEditingController(text: (saved?.lon ?? 76.95).toString());
  }

  @override
  void dispose() {
    _lat.dispose();
    _lon.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final lat = double.tryParse(_lat.text.replaceAll(',', '.'));
    final lon = double.tryParse(_lon.text.replaceAll(',', '.'));
    if (lat == null || lon == null || lat < -90 || lat > 90 || lon < -180 || lon > 180) {
      setState(() => _error = 'Широта −90…90, долгота −180…180');
      return;
    }
    await ref.read(weatherControllerProvider.notifier).setManualPoint(lat, lon);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Координаты для погоды'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Если GPS недоступен, введите координаты вручную. Они округляются до ~10 км '
            'и не сохраняются на сервере.',
            style: TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _lat,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                  decoration: const InputDecoration(labelText: 'Широта'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _lon,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                  decoration: const InputDecoration(labelText: 'Долгота'),
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Отмена')),
        FilledButton(onPressed: _save, child: const Text('Сохранить')),
      ],
    );
  }
}
