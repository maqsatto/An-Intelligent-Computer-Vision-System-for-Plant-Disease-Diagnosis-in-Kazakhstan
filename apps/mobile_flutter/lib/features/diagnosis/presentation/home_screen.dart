import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/providers.dart';
import '../../../core/error/failure.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../catalog/domain/crop.dart';
import '../../history/presentation/history_screen.dart';
import '../../model/presentation/model_screen.dart';
import '../../settings/presentation/api_origin_dialog.dart';
import '../../weather/presentation/weather_card.dart';
import '../../weather/presentation/weather_controller.dart';
import '../domain/diagnosis.dart';
import 'result_screen.dart';
import 'widgets.dart';

const int maxPhotoBytes = 10 * 1024 * 1024;

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _picker = ImagePicker();
  Uint8List? _photo;
  String? _photoError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mode = ref.watch(modeControllerProvider);
    final catalog = ref.watch(catalogControllerProvider);
    final selected = ref.watch(selectedCropProvider);
    final diagnosis = ref.watch(diagnosisControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('AgroVision KZ'),
        actions: [
          if (mode == DiagnosisMode.server)
            IconButton(
              tooltip: 'Адрес API',
              onPressed: () => showApiOriginDialog(context),
              icon: const Icon(Icons.dns_outlined),
            ),
          if (mode == DiagnosisMode.server)
            IconButton(
              tooltip: 'О модели',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const ModelScreen()),
              ),
              icon: const Icon(Icons.info_outline),
            ),
          IconButton(
            tooltip: 'История',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const HistoryScreen()),
            ),
            icon: const Icon(Icons.history),
          ),
          if (mode == DiagnosisMode.server)
            IconButton(
              tooltip: 'Выйти',
              onPressed: () => ref.read(authControllerProvider.notifier).signOut(),
              icon: const Icon(Icons.logout),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          ModeSwitch(
            mode: mode,
            onChanged: (next) => ref.read(modeControllerProvider.notifier).select(next),
          ),
          const SizedBox(height: 12),
          if (mode == DiagnosisMode.onDevice) const _LocalModeNotice(),
          const WeatherCard(),
          const SizedBox(height: 8),
          catalog.when(
            loading: () => const LinearProgressIndicator(),
            error: (error, _) => _FailureBanner(
              failure: error is Failure ? error : const UnknownFailure(),
              onRetry: () => ref.invalidate(catalogControllerProvider),
            ),
            data: (crops) => _CropChips(
              crops: crops,
              selectedId: selected,
              onSelected: (id) => ref.read(selectedCropProvider.notifier).select(id),
            ),
          ),
          const SizedBox(height: 16),
          _PhotoPicker(
            photo: _photo,
            error: _photoError,
            onPick: () => _pick(ImageSource.gallery),
            onShoot: () => _pick(ImageSource.camera),
            onClear: () => setState(() {
              _photo = null;
              _photoError = null;
            }),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _photo == null || diagnosis.isLoading ? null : _analyze,
            icon: diagnosis.isLoading
                ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.search),
            label: Text(diagnosis.isLoading ? 'Анализируем…' : 'Определить болезнь'),
          ),
          if (diagnosis.hasError) ...[
            const SizedBox(height: 12),
            _FailureBanner(
              failure: diagnosis.error is Failure ? diagnosis.error! as Failure : const UnknownFailure(),
              onRetry: _photo == null ? null : _analyze,
            ),
          ],
          if (diagnosis.value case final result?) ...[
            const SizedBox(height: 16),
            _ResultPreview(diagnosis: result),
          ],
          const SizedBox(height: 20),
          Text(
            'Результат носит ориентировочный характер и не заменяет осмотр агронома '
            'или лабораторный анализ.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Future<void> _pick(ImageSource source) async {
    try {
      final file = await _picker.pickImage(source: source, imageQuality: 92, maxWidth: 2048);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      if (bytes.length > maxPhotoBytes) {
        setState(() => _photoError = 'Файл больше 10 МБ. Уменьшите фото и попробуйте снова.');
        return;
      }
      setState(() {
        _photo = bytes;
        _photoError = null;
      });
      ref.read(diagnosisControllerProvider.notifier).reset();
    } on Exception {
      if (!mounted) return;
      setState(() => _photoError = 'Не удалось открыть фото. Попробуйте другой файл.');
    }
  }

  Future<void> _analyze() async {
    final photo = _photo;
    if (photo == null) return;
    final result = await ref
        .read(diagnosisControllerProvider.notifier)
        .analyze(LeafPhoto(bytes: photo));
    if (result == null || !mounted) return;
    await ref.read(weatherControllerProvider.notifier).refresh();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ResultScreen(diagnosis: result)),
    );
  }
}

class _CropChips extends StatelessWidget {
  const _CropChips({required this.crops, required this.selectedId, required this.onSelected});

  final List<Crop> crops;
  final String? selectedId;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final usable = crops.where((crop) => crop.isAuto || crop.supportsAnalysis || crop.classes.isNotEmpty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Культура', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final crop in usable)
              ChoiceChip(
                label: Text(crop.name),
                selected: crop.id == selectedId,
                onSelected: (_) => onSelected(crop.id),
              ),
          ],
        ),
      ],
    );
  }
}

class _PhotoPicker extends StatelessWidget {
  const _PhotoPicker({
    required this.photo,
    required this.error,
    required this.onPick,
    required this.onShoot,
    required this.onClear,
  });

  final Uint8List? photo;
  final String? error;
  final VoidCallback onPick;
  final VoidCallback onShoot;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Фото листа', style: theme.textTheme.titleSmall),
            const SizedBox(height: 12),
            if (photo == null)
              InkWell(
                onTap: onPick,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  height: 180,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFDDE5D8)),
                    color: const Color(0xFFF1F5EC),
                  ),
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_photo_alternate_outlined, size: 44),
                      SizedBox(height: 8),
                      Text('Нажмите, чтобы выбрать фото'),
                      SizedBox(height: 4),
                      Text('JPG, PNG, WebP · до 10 МБ', style: TextStyle(fontSize: 12)),
                    ],
                  ),
                ),
              )
            else
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(photo!, height: 220, width: double.infinity, fit: BoxFit.cover),
              ),
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onPick,
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Файл'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onShoot,
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: const Text('Камера'),
                  ),
                ),
                if (photo != null) ...[
                  const SizedBox(width: 8),
                  IconButton(onPressed: onClear, tooltip: 'Убрать фото', icon: const Icon(Icons.close)),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ResultPreview extends StatelessWidget {
  const _ResultPreview({required this.diagnosis});

  final Diagnosis diagnosis;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final best = diagnosis.best;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StatusBadge(status: diagnosis.status),
            const SizedBox(height: 10),
            Text(
              best == null ? 'Результат наблюдения' : conditionTitle(diagnosis),
              style: theme.textTheme.titleMedium,
            ),
            if (best != null) ...[
              const SizedBox(height: 8),
              ProbabilityBar(value: best.probability),
              const SizedBox(height: 6),
              Text('Уверенность модели: ${percent(best.probability)}', style: theme.textTheme.bodySmall),
            ],
            const SizedBox(height: 8),
            Text(diagnosis.provenance.modelLabel, style: theme.textTheme.bodySmall),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => ResultScreen(diagnosis: diagnosis)),
              ),
              child: const Text('Подробнее'),
            ),
          ],
        ),
      ),
    );
  }
}

class _LocalModeNotice extends StatelessWidget {
  const _LocalModeNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF6E0),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Text(
        'Локальный режим: модель работает на телефоне, без интернета и аккаунта. '
        'Она обучена на лабораторных фото PlantVillage и в поле не проверялась; '
        'это не диагноз.',
        style: TextStyle(fontSize: 13),
      ),
    );
  }
}

class _FailureBanner extends StatelessWidget {
  const _FailureBanner({required this.failure, this.onRetry});

  final Failure failure;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(failure.message, style: TextStyle(color: theme.colorScheme.onErrorContainer)),
          if (onRetry != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(onPressed: onRetry, child: const Text('Повторить')),
            ),
        ],
      ),
    );
  }
}

extension on AsyncValue<Diagnosis?> {
  bool get hasError => this is AsyncError;
}
