import '../../community/community_screen.dart';
import '../../community/profile_screen.dart';
import 'dart:async';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/theme.dart';
import '../../../app/ui.dart';
import '../../../core/error/failure.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../catalog/domain/crop.dart';
import '../../history/presentation/history_screen.dart';
import '../../model/presentation/model_screen.dart';
import '../../queue/presentation/queue_banner.dart';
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
  Timer? _queueTimer;

  @override
  void initState() {
    super.initState();
    _queueTimer = Timer.periodic(const Duration(seconds: 15), (_) => _syncQueue());
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncQueue());
  }

  @override
  void dispose() {
    _queueTimer?.cancel();
    super.dispose();
  }

  Future<void> _syncQueue() async {
    if (!mounted) return;
    if (ref.read(modeControllerProvider) != DiagnosisMode.server) return;
    final items = ref.read(queueControllerProvider).value ?? const [];
    if (items.isEmpty) return;
    final sent = await ref.read(queueControllerProvider.notifier).syncNow();
    if (sent > 0 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Отправлено из очереди: $sent')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final mode = ref.watch(modeControllerProvider);
    final catalog = ref.watch(catalogControllerProvider);
    final selected = ref.watch(selectedCropProvider);
    final diagnosis = ref.watch(diagnosisControllerProvider);
    final session = ref.watch(authControllerProvider);

    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              _Header(
                mode: mode,
                initials: session == null ? 'A' : initialsOf(session.account.displayName),
                onHistory: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const HistoryScreen()),
                ),
                onModel: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const ModelScreen()),
                ),
                onServer: () => showApiOriginDialog(context),
                onProfile: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const ProfileScreen()),
                ),
              ),
              const SizedBox(height: 14),
              _Hero(onPick: () => _pick(ImageSource.gallery)),
              const SizedBox(height: 14),
              if (mode == DiagnosisMode.server) ...[
                FilledButton.tonal(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const CommunitiesScreen()),
                  ),
                  child: const Text('Сообщества'),
                ),
                const SizedBox(height: 14),
              ],
              _ModeSwitch(
                mode: mode,
                onChanged: (next) => ref.read(modeControllerProvider.notifier).select(next),
              ),
              if (mode == DiagnosisMode.onDevice) ...[
                const SizedBox(height: 12),
                const Notice(
                  title: 'Локальный режим',
                  body: 'Модель работает на телефоне, без интернета и аккаунта. '
                      'Обучена на лабораторных PlantVillage и в поле не проверялась — это не диагноз.',
                  tone: NoticeTone.warn,
                ),
              ],
              const SizedBox(height: 14),
              const QueueBanner(),
              const WeatherCard(),
              const SizedBox(height: 18),
              catalog.when(
                loading: () => const LinearProgressIndicator(minHeight: 2),
                error: (error, _) => Notice(
                  body: error is Failure ? error.message : 'Не удалось загрузить культуры.',
                  tone: NoticeTone.bad,
                ),
                data: (crops) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionTitle('Культура'),
                    _CropChips(
                      crops: crops,
                      selectedId: selected,
                      onSelected: (id) => ref.read(selectedCropProvider.notifier).select(id),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const SectionTitle('Фото листа'),
              _PhotoCard(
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
              GradientButton(
                label: diagnosis.isLoading ? 'Анализируем…' : 'Определить болезнь',
                icon: diagnosis.isLoading ? null : Icons.center_focus_strong_rounded,
                loading: diagnosis.isLoading,
                onPressed: _photo == null || diagnosis.isLoading ? null : _analyze,
              ),
              if (diagnosis.hasError) ...[
                const SizedBox(height: 12),
                Notice(
                  body: diagnosis.error is Failure
                      ? (diagnosis.error! as Failure).message
                      : 'Не удалось выполнить анализ.',
                  tone: NoticeTone.bad,
                ),
              ],
              if (diagnosis.value case final result?) ...[
                const SizedBox(height: 16),
                _ResultPreview(diagnosis: result),
              ],
              const SizedBox(height: 20),
              const Text(
                'Результат носит ориентировочный характер и не заменяет осмотр агронома '
                'или лабораторный анализ.',
                style: TextStyle(fontSize: 12, color: AgroColors.muted, height: 1.4),
              ),
            ],
          ),
        ),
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
    final result = await ref.read(diagnosisControllerProvider.notifier).analyze(LeafPhoto(bytes: photo));
    if (result == null || !mounted) return;
    await ref.read(weatherControllerProvider.notifier).refresh();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ResultScreen(diagnosis: result)),
    );
  }
}

String initialsOf(String? name) {
  final text = name?.trim();
  return text == null || text.isEmpty ? 'A' : text.substring(0, 1).toUpperCase();
}

class _Header extends StatelessWidget {
  const _Header({
    required this.mode,
    required this.initials,
    required this.onHistory,
    required this.onModel,
    required this.onServer,
    required this.onProfile,
  });

  final DiagnosisMode mode;
  final String initials;
  final VoidCallback onHistory;
  final VoidCallback onModel;
  final VoidCallback onServer;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const BrandMark(size: 40),
        const SizedBox(width: 10),
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'AgroVision',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.3),
            ),
            Text(
              'KZ · диагностика листа',
              style: TextStyle(fontSize: 10, color: AgroColors.muted, letterSpacing: 0.4),
            ),
          ],
        ),
        const Spacer(),
        SurfaceIconButton(icon: Icons.history_rounded, tooltip: 'История', onPressed: onHistory),
        if (mode == DiagnosisMode.server) ...[
          const SizedBox(width: 8),
          SurfaceIconButton(icon: Icons.dns_outlined, tooltip: 'Адрес API', onPressed: onServer),
          const SizedBox(width: 8),
          SurfaceIconButton(icon: Icons.info_outline_rounded, tooltip: 'О модели', onPressed: onModel),
          const SizedBox(width: 8),
          Tooltip(
            message: 'Профиль',
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onProfile,
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AgroColors.tint,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Center(
                  child: Text(
                    initials,
                    style: const TextStyle(
                      color: AgroColors.brandDark,
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.onPick});

  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2C8F55), AgroColors.brandDark],
        ),
        boxShadow: const [
          BoxShadow(color: Color(0x33104D29), blurRadius: 26, offset: Offset(0, 14)),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -70,
            top: -80,
            child: Container(
              width: 200,
              height: 200,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0x14FFFFFF),
              ),
            ),
          ),
          Positioned(
            right: 30,
            bottom: -90,
            child: Container(
              width: 150,
              height: 150,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0x1AD9F5C2),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0x29FFFFFF),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'ИССЛЕДОВАТЕЛЬСКИЙ РЕЖИМ',
                  style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 0.6),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Диагностика болезней растений',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 27,
                  height: 1.15,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.8,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Один лист, дневной свет. Результат — гипотеза, которую стоит показать агроному.',
                style: TextStyle(color: Color(0xDBFFFFFF), fontSize: 13.5, height: 1.4),
              ),
              const SizedBox(height: 16),
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: onPick,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.photo_camera_rounded, size: 18, color: AgroColors.brandDark),
                        SizedBox(width: 8),
                        Text(
                          'Открыть галерею',
                          style: TextStyle(
                            color: AgroColors.brandDark,
                            fontWeight: FontWeight.w800,
                            fontSize: 14.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.mode, required this.onChanged});

  final DiagnosisMode mode;
  final ValueChanged<DiagnosisMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AgroColors.surfaceAlt,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AgroColors.border),
      ),
      child: Row(
        children: [
          _segment('Онлайн', Icons.cloud_outlined, mode == DiagnosisMode.server, () => onChanged(DiagnosisMode.server)),
          _segment('Локально', Icons.smartphone_rounded, mode == DiagnosisMode.onDevice, () => onChanged(DiagnosisMode.onDevice)),
        ],
      ),
    );
  }

  Widget _segment(String label, IconData icon, bool active, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: active ? AgroColors.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            boxShadow: active
                ? const [BoxShadow(color: Color(0x14102A1A), blurRadius: 10, offset: Offset(0, 4))]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: active ? AgroColors.brand : AgroColors.muted),
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                  color: active ? AgroColors.brandDark : AgroColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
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
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final crop in usable)
          ChoiceChip(
            label: Text(crop.name),
            selected: crop.id == selectedId,
            onSelected: (_) => onSelected(crop.id),
            showCheckmark: false,
            labelStyle: TextStyle(
              fontWeight: FontWeight.w700,
              color: crop.id == selectedId ? Colors.white : AgroColors.text,
            ),
          ),
      ],
    );
  }
}

class _PhotoCard extends StatelessWidget {
  const _PhotoCard({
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
    return SoftCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          if (photo == null)
            InkWell(
              onTap: onPick,
              borderRadius: BorderRadius.circular(18),
              child: Container(
                height: 176,
                decoration: BoxDecoration(
                  color: AgroColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AgroColors.border),
                ),
                child: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add_photo_alternate_outlined, size: 42, color: AgroColors.brand),
                    SizedBox(height: 10),
                    Text('Нажмите, чтобы выбрать фото', style: TextStyle(fontWeight: FontWeight.w700)),
                    SizedBox(height: 4),
                    Text('JPG, PNG, WebP · до 10 МБ', style: TextStyle(fontSize: 12, color: AgroColors.muted)),
                  ],
                ),
              ),
            )
          else
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Stack(
                children: [
                  Image.memory(photo!, height: 220, width: double.infinity, fit: BoxFit.cover),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Material(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(999),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: onClear,
                        child: const Padding(
                          padding: EdgeInsets.all(7),
                          child: Icon(Icons.close_rounded, color: Colors.white, size: 18),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (error != null) ...[
            const SizedBox(height: 10),
            Notice(body: error!, tone: NoticeTone.bad),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onPick,
                  icon: const Icon(Icons.photo_library_outlined, size: 19),
                  label: const Text('Файл'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onShoot,
                  icon: const Icon(Icons.photo_camera_outlined, size: 19),
                  label: const Text('Камера'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ResultPreview extends StatelessWidget {
  const _ResultPreview({required this.diagnosis});

  final Diagnosis diagnosis;

  @override
  Widget build(BuildContext context) {
    final best = diagnosis.best;
    final tone = switch (diagnosis.status) {
      DiagnosisStatus.confident => AgroColors.brand,
      DiagnosisStatus.uncertain => AgroColors.warningText,
      DiagnosisStatus.unrecognized => AgroColors.danger,
    };
    return SoftCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 5,
            height: 118,
            decoration: BoxDecoration(color: tone, borderRadius: BorderRadius.circular(999)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StatusBadge(status: diagnosis.status),
                const SizedBox(height: 10),
                Text(
                  best == null ? 'Результат наблюдения' : conditionTitle(diagnosis),
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.3),
                ),
                if (best != null) ...[
                  const SizedBox(height: 10),
                  Meter(
                    value: best.probability,
                    tone: diagnosis.status == DiagnosisStatus.confident ? MeterTone.good : MeterTone.warn,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text(
                        'Уверенность ${percent(best.probability)}',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: (_) => ResultScreen(diagnosis: diagnosis)),
                        ),
                        child: const Text('Подробнее'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
