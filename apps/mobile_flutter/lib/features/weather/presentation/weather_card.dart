import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../diagnosis/domain/diagnosis.dart';
import '../../diagnosis/presentation/widgets.dart';
import '../../../app/providers.dart';
import '../domain/weather_risk.dart';
import 'weather_controller.dart';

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
              title: const Text('РЈС‡РµСЃС‚СЊ РїРѕРіРѕРґСѓ РІ РјРѕРµР№ С‚РѕС‡РєРµ'),
              subtitle: const Text(
                'РќРµРѕР±СЏР·Р°С‚РµР»СЊРЅРѕ. РљРѕРѕСЂРґРёРЅР°С‚С‹ РѕРєСЂСѓРіР»СЏСЋС‚СЃСЏ РґРѕ ~10 РєРј Рё РЅРµ СЃРѕС…СЂР°РЅСЏСЋС‚СЃСЏ.',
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
                  'РџРѕРіРѕРґРЅС‹Р№ СЃРµСЂРІРёСЃ РЅРµРґРѕСЃС‚СѓРїРµРЅ вЂ” РїСЂРѕРіРЅРѕР· РЅРµ РїРѕРєР°Р·Р°РЅ. Р”РёР°РіРЅРѕСЃС‚РёРєР° СЂР°Р±РѕС‚Р°РµС‚.',
                  style: theme.textTheme.bodySmall,
                ),
                data: (risk) => risk == null
                    ? Text(
                        'Р“РµРѕРїРѕР·РёС†РёСЏ РЅРµРґРѕСЃС‚СѓРїРЅР°. Р Р°Р·СЂРµС€РёС‚Рµ РґРѕСЃС‚СѓРї РІ РЅР°СЃС‚СЂРѕР№РєР°С… С‚РµР»РµС„РѕРЅР°.',
                        style: theme.textTheme.bodySmall,
                      )
                    : _WeatherBody(risk: risk),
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
      if (risk.facts.temperatureMean != null) '${risk.facts.temperatureMean} В°C Р·Р° 48 С‡',
      if (risk.facts.humidityMean != null) 'РІР»Р°Р¶РЅРѕСЃС‚СЊ ${risk.facts.humidityMean} %',
      '${risk.facts.wetHours} С‡ СЃ RH в‰Ґ 90 %',
      if (risk.facts.rainNext24h != null) 'РґРѕР¶РґСЊ ${risk.facts.rainNext24h} РјРј',
      if (risk.facts.windMaxNext24h != null) 'РІРµС‚РµСЂ РґРѕ ${risk.facts.windMaxNext24h} Рј/СЃ',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(facts.join(' В· '), style: theme.textTheme.bodySmall),
        const SizedBox(height: 10),
        if (risk.risks.isEmpty)
          Text('Р”Р»СЏ СЌС‚РѕР№ РєСѓР»СЊС‚СѓСЂС‹ РѕС‚РґРµР»СЊРЅРѕРіРѕ РїРѕРіРѕРґРЅРѕРіРѕ РїСЂР°РІРёР»Р° РїРѕРєР° РЅРµС‚.', style: theme.textTheme.bodyMedium)
        else
          for (final entry in risk.risks.entries.take(4))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${humanCondition(entry.key)}: СЂРёСЃРє ${entry.value.label}.',
                    style: theme.textTheme.bodyMedium,
                  ),
                  if (entry.value.why != null)
                    Text(entry.value.why!, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
        Text('РћРєРЅРѕ РґР»СЏ РѕР±СЂР°Р±РѕС‚РєРё: ${risk.sprayOk ? 'РґР°' : 'РЅРµС‚'}.', style: theme.textTheme.bodyMedium),
        const SizedBox(height: 6),
        Text(
          'Рсточник: ${risk.source} · ${risk.fetchedAt.toLocal()} · '
          'ориентировочно, пороги не валидированы',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}
