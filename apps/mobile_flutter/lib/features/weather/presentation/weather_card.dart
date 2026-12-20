import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../app/theme.dart';
import '../../../app/ui.dart';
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

    ref.listen(selectedCropProvider, (previous, next) {
      if (previous != next && ref.read(weatherEnabledProvider)) {
        ref.read(weatherControllerProvider.notifier).refresh();
      }
    });

    return SoftCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AgroColors.tint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.cloud_outlined, size: 21, color: AgroColors.brand),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Погода и риск', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    Text(
                      'Необязательно · координаты не сохраняются',
                      style: TextStyle(fontSize: 11.5, color: AgroColors.muted),
                    ),
                  ],
                ),
              ),
              Switch(
                value: enabled,
                activeThumbColor: Colors.white,
                activeTrackColor: AgroColors.brand,
                onChanged: (value) {
                  ref.read(weatherEnabledProvider.notifier).toggle(value);
                  if (value) {
                    ref.read(weatherControllerProvider.notifier).refresh();
                  } else {
                    ref.read(weatherControllerProvider.notifier).clear();
                  }
                },
              ),
            ],
          ),
          if (enabled) ...[
            const SizedBox(height: 10),
            weather.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: LinearProgressIndicator(minHeight: 3),
              ),
              error: (_, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Notice(
                    body: 'Погодный сервис недоступен. Диагностика работает без прогноза.',
                    tone: NoticeTone.warn,
                  ),
                  TextButton(
                    onPressed: () => ref.read(weatherControllerProvider.notifier).refresh(),
                    child: const Text('Повторить'),
                  ),
                ],
              ),
              data: (risk) => risk == null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Выберите культуру (или сделайте анализ), чтобы показать погодный риск. '
                          'Если GPS недоступен — укажите координаты вручную.',
                          style: TextStyle(fontSize: 12.5, color: AgroColors.muted, height: 1.35),
                        ),
                        TextButton.icon(
                          onPressed: () => showWeatherPointDialog(context),
                          icon: const Icon(Icons.edit_location_alt_outlined, size: 18),
                          label: const Text('Указать координаты'),
                        ),
                      ],
                    )
                  : _WeatherBody(risk: risk),
            ),
          ],
        ],
      ),
    );
  }
}

class _WeatherBody extends StatelessWidget {
  const _WeatherBody({required this.risk});

  final WeatherRisk risk;

  @override
  Widget build(BuildContext context) {
    final chips = <String>[
      if (risk.facts.temperatureMean != null) '${risk.facts.temperatureMean} °C за 48 ч',
      if (risk.facts.humidityMean != null) 'влажность ${risk.facts.humidityMean} %',
      '${risk.facts.wetHours} ч с RH ≥ 90 %',
      if (risk.facts.rainNext24h != null) 'дождь ${risk.facts.rainNext24h} мм',
      if (risk.facts.windMaxNext24h != null) 'ветер ${risk.facts.windMaxNext24h} м/с',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final text in chips)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: AgroColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(text, style: const TextStyle(fontSize: 11.5, color: AgroColors.text)),
              ),
          ],
        ),
        if (risk.history case final history?) ...[
          const SizedBox(height: 8),
          Text(
            'За ${history.days} дн.: ${history.wetDays7d} влажных, дождь ${history.rain7d} мм '
            '(14 дн.: ${history.rain14d} мм)',
            style: const TextStyle(fontSize: 12, color: AgroColors.muted),
          ),
        ],
        if (risk.forecast.isNotEmpty) ...[
          const SizedBox(height: 12),
          _ForecastStrip(forecast: risk.forecast),
        ],
        const SizedBox(height: 10),
        if (risk.risks.isEmpty)
          const Text(
            'Для этой культуры отдельного погодного правила пока нет.',
            style: TextStyle(fontSize: 13, color: AgroColors.muted),
          )
        else
          for (final entry in risk.risks.entries.take(4))
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AgroColors.surfaceAlt,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 5, right: 8),
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: switch (entry.value.level) {
                              'high' => AgroColors.danger,
                              'medium' => const Color(0xFFB26A00),
                              _ => AgroColors.brand,
                            },
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          '${humanCondition(entry.key)}: риск ${entry.value.label}.'
                          '${entry.value.favorableDays7d != null ? ' Сейчас: ${entry.value.currentLabel}; за неделю ${entry.value.favorableDays7d} из ${entry.value.daysWithData7d ?? 7} дней благоприятны.' : ''}',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, height: 1.35),
                        ),
                      ),
                    ],
                  ),
                  if (entry.value.why != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 16, top: 4),
                      child: Text(
                        entry.value.why!,
                        style: const TextStyle(fontSize: 12, color: AgroColors.muted, height: 1.35),
                      ),
                    ),
                ],
              ),
            ),
        Row(
          children: [
            Icon(
              risk.sprayOk ? Icons.check_circle_outline_rounded : Icons.do_not_disturb_alt_rounded,
              size: 17,
              color: risk.sprayOk ? AgroColors.brand : AgroColors.muted,
            ),
            const SizedBox(width: 6),
            Text(
              'Окно для обработки: ${risk.sprayOk ? 'да' : 'нет'}',
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Источник: ${risk.source} · ${risk.fetchedAt.toLocal()} · ориентировочно, пороги не валидированы',
          style: const TextStyle(fontSize: 11, color: AgroColors.muted),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => showWeatherPointDialog(context),
            icon: const Icon(Icons.edit_location_alt_outlined, size: 17),
            label: const Text('Изменить координаты'),
          ),
        ),
      ],
    );
  }
}

class _ForecastStrip extends StatelessWidget {
  const _ForecastStrip({required this.forecast});

  final List<WeatherForecastDay> forecast;

  static const _labels = ['Сегодня', 'Завтра', '+2 дня'];

  @override
  Widget build(BuildContext context) {
    String? condition;
    for (final day in forecast) {
      if (day.risks.isNotEmpty) {
        condition = day.risks.keys.first;
        break;
      }
    }
    if (condition == null) return const SizedBox.shrink();
    final title = humanCondition(condition);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Прогноз на 3 дня · $title',
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (var index = 0; index < forecast.length && index < 3; index++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _ForecastBar(
                    label: _labels[index],
                    level: forecast[index].risks[condition] ?? 'low',
                    rainMm: forecast[index].rainMm,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _ForecastBar extends StatelessWidget {
  const _ForecastBar({required this.label, required this.level, required this.rainMm});

  final String label;
  final String level;
  final double rainMm;

  @override
  Widget build(BuildContext context) {
    final (fraction, color, caption) = switch (level) {
      'high' => (1.0, AgroColors.danger, 'высокий'),
      'medium' => (0.62, const Color(0xFFCC8A1E), 'умеренный'),
      _ => (0.3, AgroColors.brand, 'низкий'),
    };
    return Column(
      children: [
        Container(
          height: 46,
          alignment: Alignment.bottomCenter,
          decoration: BoxDecoration(
            color: AgroColors.surfaceAlt,
            borderRadius: BorderRadius.circular(10),
          ),
          child: FractionallySizedBox(
            heightFactor: fraction,
            child: Container(
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ),
        const SizedBox(height: 5),
        Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
        Text(
          '$caption · ${rainMm.toStringAsFixed(1)} мм',
          style: const TextStyle(fontSize: 10, color: AgroColors.muted),
        ),
      ],
    );
  }
}
