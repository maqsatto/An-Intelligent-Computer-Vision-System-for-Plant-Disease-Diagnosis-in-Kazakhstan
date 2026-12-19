import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../diagnosis/domain/diagnosis.dart';
import '../../diagnosis/presentation/widgets.dart';
import '../domain/weather_risk.dart';
import 'weather_controller.dart';
import 'weather_point_dialog.dart';

class WeatherCard extends ConsumerWidget {
  const WeatherCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(modeControllerProvider);
    if (mode != DiagnosisMode.server) return const SizedBox.shrink();
    final enabled = ref.watch(weatherEnabledProvider);
    final weather = ref.watch(weatherControllerProvider);
    final theme = Theme.of(context);

    ref.listen(selectedCropProvider, (previous, next) {
      if (previous != next && ref.read(weatherEnabledProvider)) {
        ref.read(weatherControllerProvider.notifier).refresh();
      }
    });

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Учесть погоду в моей точке'),
              subtitle: const Text(
                'Необязательно. Координаты округляются до ~10 км и не сохраняются.',
                style: TextStyle(fontSize: 12),
              ),
              value: enabled,
              onChanged: (value) {
                ref.read(weatherEnabledProvider.notifier).toggle(value);
                if (value) {
                  ref.read(weatherControllerProvider.notifier).refresh();
                } else {
                  ref.read(weatherControllerProvider.notifier).clear();
                }
              },
            ),
            if (enabled)
              weather.when(
                loading: () => const LinearProgressIndicator(),
                error: (_, _) => Text(
                  'Погодный сервис недоступен — прогноз не показан. Диагностика работает.',
                  style: theme.textTheme.bodySmall,
                ),
                data: (risk) => risk == null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Геопозиция недоступна. Разрешите доступ или введите координаты вручную.',
                            style: theme.textTheme.bodySmall,
                          ),
                          TextButton(
                            onPressed: () => showWeatherPointDialog(context),
                            child: const Text('Указать координаты'),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _WeatherBody(risk: risk),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              onPressed: () => showWeatherPointDialog(context),
                              child: const Text('Изменить координаты'),
                            ),
                          ),
                        ],
                      ),
              ),
          ],
        ),
      ),
    );
  }
}

class _WeatherBody extends StatelessWidget {
  const _WeatherBody({required this.risk});

  final WeatherRisk risk;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final facts = <String>[
      if (risk.facts.temperatureMean != null) '${risk.facts.temperatureMean} °C за 48 ч',
      if (risk.facts.humidityMean != null) 'влажность ${risk.facts.humidityMean} %',
      '${risk.facts.wetHours} ч с RH ≥ 90 %',
      if (risk.facts.rainNext24h != null) 'дождь ${risk.facts.rainNext24h} мм',
      if (risk.facts.windMaxNext24h != null) 'ветер до ${risk.facts.windMaxNext24h} м/с',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(facts.join(' · '), style: theme.textTheme.bodySmall),
        if (risk.history case final history?)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'За ${history.days} дн.: ${history.wetDays7d} влажных, дождь ${history.rain7d} мм '
              '(14 дн.: ${history.rain14d} мм).',
              style: theme.textTheme.bodySmall,
            ),
          ),
        const SizedBox(height: 10),
        if (risk.risks.isEmpty)
          Text('Для этой культуры отдельного погодного правила пока нет.', style: theme.textTheme.bodyMedium)
        else
          for (final entry in risk.risks.entries.take(4))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${humanCondition(entry.key)}: риск ${entry.value.label}.'
                    '${entry.value.favorableDays7d != null ? ' Сейчас: ${entry.value.currentLabel}; за неделю ${entry.value.favorableDays7d} из ${entry.value.daysWithData7d ?? 7} дней благоприятны.' : ''}',
                    style: theme.textTheme.bodyMedium,
                  ),
                  if (entry.value.why != null)
                    Text(entry.value.why!, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
        Text('Окно для обработки: ${risk.sprayOk ? 'да' : 'нет'}.', style: theme.textTheme.bodyMedium),
        const SizedBox(height: 6),
        Text(
          'Источник: ${risk.source} · ${risk.fetchedAt.toLocal()} · '
          'ориентировочно, пороги не валидированы',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}
