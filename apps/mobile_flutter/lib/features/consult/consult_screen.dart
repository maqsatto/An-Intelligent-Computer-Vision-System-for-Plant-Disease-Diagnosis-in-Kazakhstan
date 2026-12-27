import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../app/providers.dart';
import '../../core/http/api_client.dart';
import '../diagnosis/domain/diagnosis.dart';
import '../diagnosis/presentation/widgets.dart';
import '../history/domain/history_entry.dart';

class ConsultScreen extends ConsumerStatefulWidget {
  const ConsultScreen({super.key, required this.assessmentId});

  final String assessmentId;

  @override
  ConsumerState<ConsultScreen> createState() => _ConsultScreenState();
}

class _ConsultScreenState extends ConsumerState<ConsultScreen> {
  final _input = TextEditingController();
  final List<Map<String, String>> _turns = [];
  bool _busy = false;
  String? _error;

  String get _path => '/v1/assessments/${widget.assessmentId}/consult';

  ApiClient _api() {
    final token = ref.read(tokenHolderProvider).value;
    return ApiClient(
      origin: ref.read(apiOriginProvider),
      tokenProvider: () => token,
      timeout: const Duration(seconds: 180),
    );
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _busy = true);
    try {
      final body = await _api().get(_path);
      if (!mounted) return;
      setState(() {
        for (final item in body['items'] as List) {
          _turns.add({'role': item['role'] as String, 'text': item['text'] as String});
        }
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Не удалось загрузить переписку.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _send([String? preset, String? attach]) async {
    var text = (preset ?? _input.text).trim();
    if (attach != null && text.isEmpty) text = 'Что с этим растением и что делать?';
    if (text.isEmpty || _busy) return;
    setState(() {
      _turns.add({'role': 'user', 'text': attach == null ? text : '📎 Анализ\n$text'});
      _busy = true;
      _error = null;
    });
    _input.clear();
    try {
      final body = await _api().postJson(_path, {'text': text, 'attach': ?attach});
      if (mounted) setState(() => _turns.add({'role': 'assistant', 'text': body['reply'] as String}));
    } catch (_) {
      if (mounted) {
        setState(() {
          _turns.removeLast();
          _input.text = text;
          _error = 'Консультант не ответил. Попробуйте ещё раз.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _attach() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (value, label) in const [
              ('history', 'Анализ из истории'),
              ('camera', 'Сфотографировать'),
              ('gallery', 'Фото из галереи'),
            ])
              ListTile(title: Text(label), onTap: () => Navigator.of(context).pop(value)),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'history') {
      await _fromHistory();
    } else {
      await _fromPhoto(choice == 'camera' ? ImageSource.camera : ImageSource.gallery);
    }
  }

  Future<void> _fromHistory() async {
    final result = await ref.read(historyRepositoryProvider).page();
    if (!mounted) return;
    final entries = result.fold((list) => list, (_) => <HistoryEntry>[]);
    final usable = [
      for (final e in entries)
        if (e.assessmentId != null && e.conditionId != null && e.assessmentId != widget.assessmentId) e,
    ];
    if (usable.isEmpty) {
      setState(() => _error = 'В истории нет других анализов.');
      return;
    }
    final id = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          children: [
            for (final e in usable)
              ListTile(
                title: Text(humanCondition(e.conditionId!)),
                subtitle: Text(e.createdAt.toLocal().toString().substring(0, 16)),
                onTap: () => Navigator.of(context).pop(e.assessmentId),
              ),
          ],
        ),
      ),
    );
    if (id != null && mounted) await _send(null, id);
  }

  Future<void> _fromPhoto(ImageSource source) async {
    final file = await ImagePicker().pickImage(source: source, imageQuality: 92, maxWidth: 2048);
    if (file == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final bytes = await file.readAsBytes();
    final result = await ref.read(serverDiagnosisRepositoryProvider).diagnose(photo: LeafPhoto(bytes: bytes));
    if (!mounted) return;
    setState(() => _busy = false);
    final diagnosis = result.fold<Diagnosis?>((d) => d, (_) => null);
    final id = diagnosis?.assessmentId;
    if (id == null || diagnosis!.status == DiagnosisStatus.unrecognized) {
      setState(() => _error = 'Не удалось распознать фото.');
      return;
    }
    await _send(null, id);
  }

  Widget _bubble(String text, {required bool mine}) {
    final colors = Theme.of(context).colorScheme;
    const round = Radius.circular(20);
    const sharp = Radius.circular(4);
    final box = Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.76),
      decoration: BoxDecoration(
        color: mine ? colors.primary : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.only(
          topLeft: round,
          topRight: round,
          bottomLeft: mine ? round : sharp,
          bottomRight: mine ? sharp : round,
        ),
      ),
      child: Text(
        text,
        style: TextStyle(color: mine ? colors.onPrimary : colors.onSurface, fontSize: 15, height: 1.4),
      ),
    );
    return Row(
      mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!mine) ...[
          CircleAvatar(
            radius: 16,
            backgroundColor: colors.primaryContainer,
            child: Icon(Icons.eco_rounded, size: 18, color: colors.onPrimaryContainer),
          ),
          const SizedBox(width: 8),
        ],
        Flexible(child: box),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final messages = <Widget>[
      _bubble('Здравствуйте! Спросите меня об уходе и профилактике по вашему диагнозу.', mine: false),
      for (final turn in _turns) _bubble(turn['text']!, mine: turn['role'] == 'user'),
      if (_busy) _bubble(_turns.isEmpty ? 'Загружаю…' : 'Печатает…', mine: false),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Бот-консультант')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                reverse: true,
                padding: const EdgeInsets.all(16),
                children: messages.reversed.toList(),
              ),
            ),
            if (_error != null) Text(_error!, style: TextStyle(color: colors.error)),
            if (_turns.isEmpty)
              Wrap(
                spacing: 8,
                children: [
                  for (final question in const ['Как ухаживать?', 'Как предотвратить?'])
                    ActionChip(label: Text(question), onPressed: () => _send(question)),
                ],
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Row(
                children: [
                  IconButton(
                    onPressed: _busy ? null : _attach,
                    icon: const Icon(Icons.attach_file_rounded),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 500,
                      decoration: InputDecoration(
                        hintText: 'Ваш вопрос',
                        counterText: '',
                        filled: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _busy ? null : _send,
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                'ИИ может ошибаться. Перед обработкой спросите агронома.',
                style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
