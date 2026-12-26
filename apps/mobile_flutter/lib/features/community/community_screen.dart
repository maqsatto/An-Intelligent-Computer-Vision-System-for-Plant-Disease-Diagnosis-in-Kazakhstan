import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/error/failure.dart';
import '../../core/http/api_client.dart';
import '../diagnosis/presentation/widgets.dart';
import '../history/data/server_history_repository.dart';
import '../history/domain/history_entry.dart';
import '../history/domain/history_repository.dart';
import 'profile_screen.dart';

const _crops = {
  'auto': 'Авто',
  'wheat': 'Пшеница',
  'sunflower': 'Подсолнечник',
  'maize': 'Кукуруза',
  'potato': 'Картофель',
  'tomato': 'Томат',
  'cucumber': 'Огурец',
  'apple': 'Яблоня',
  'grape': 'Виноград',
};

String _resultLine(String? cropId, String conditionId, num? probability) => [
      if (cropId != null) _crops[cropId] ?? cropId,
      humanCondition(conditionId),
      if (probability != null) percent(probability.toDouble()),
    ].join(' · ');

class CommunitiesScreen extends StatelessWidget {
  const CommunitiesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const chats = [('astana', 'Астана', 'Городское сообщество'), ('akmola', 'Ақмола', 'Областное сообщество')];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Сообщества'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const ProfileScreen()),
            ),
            child: const Text('Профиль'),
          ),
        ],
      ),
      body: ListView(
        children: [
          for (final (id, name, about) in chats)
            ListTile(
              leading: const Icon(Icons.forum_outlined),
              title: Text(name),
              subtitle: Text(about),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => ChatScreen(id: id, name: name)),
              ),
            ),
        ],
      ),
    );
  }
}

enum _Attach { gallery, camera, serverHistory, phoneHistory }

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.id, required this.name});

  final String id;
  final String name;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _input = TextEditingController();
  List<Map<String, dynamic>> _items = const [];
  Timer? _timer;
  bool _sending = false;
  bool _offline = false;
  Map<String, dynamic>? _replyTo;

  String get _base => '/v1/communities/${widget.id}';

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _input.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final body = await ref.read(apiClientProvider).get('$_base/messages');
      if (!mounted) return;
      setState(() {
        _items = (body['items'] as List).cast<Map<String, dynamic>>();
        _offline = false;
      });
    } catch (_) {
      if (mounted) setState(() => _offline = true);
    }
  }

  void _say(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  /// Runs one send; the typed text is cleared only after the server accepts it.
  Future<void> _submit(Future<void> Function(String text, String? replyTo) send) async {
    if (_sending) return;
    final replyTo = _replyTo;
    setState(() => _sending = true);
    try {
      await send(_input.text.trim(), replyTo?['id'] as String?);
      _input.clear();
      if (mounted && identical(_replyTo, replyTo)) setState(() => _replyTo = null);
      await _load();
    } on ApiException catch (error) {
      _say(error.message);
    } on Failure catch (failure) {
      _say(failure.message);
    } catch (_) {
      _say('Не удалось отправить');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sendText() async {
    if (_input.text.trim().isEmpty) return;
    await _submit(
      (text, replyTo) => ref
          .read(apiClientProvider)
          .postJson('$_base/messages', {'text': text, 'reply_to': replyTo}),
    );
  }

  Future<bool> _confirm(Widget preview) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Отправить в «${widget.name}»?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              preview,
              const SizedBox(height: 8),
              const Text('Фото увидят все участники чата. Текст из поля ввода уйдёт вместе с ним.'),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialog).pop(false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.of(dialog).pop(true), child: const Text('Отправить')),
        ],
      ),
    );
    return ok == true && mounted;
  }

  Future<void> _sendPhoto(Uint8List bytes, {HistoryEntry? entry}) => _submit(
        (text, replyTo) => ref.read(apiClientProvider).postMultipart(
          '$_base/photos',
          fileBytes: bytes,
          filename: 'leaf.jpg',
          fields: {
            'text': text,
            if (replyTo != null) 'reply_to': replyTo,
            if (entry != null) 'crop_id': entry.cropId,
            if (entry?.conditionId case final condition?) 'condition_id': condition,
            if (entry?.probability case final probability?) 'probability': '$probability',
          },
        ),
      );

  Future<void> _attach() async {
    final choice = await showModalBottomSheet<_Attach>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (value, icon, label) in const [
              (_Attach.gallery, Icons.photo_library_outlined, 'Фото из галереи'),
              (_Attach.camera, Icons.photo_camera_outlined, 'Сделать фото'),
              (_Attach.serverHistory, Icons.cloud_outlined, 'Результат из истории (сервер)'),
              (_Attach.phoneHistory, Icons.smartphone_rounded, 'Результат из истории (телефон)'),
            ])
              ListTile(
                leading: Icon(icon),
                title: Text(label),
                onTap: () => Navigator.of(sheet).pop(value),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    try {
      switch (choice) {
        case _Attach.gallery:
          await _pick(ImageSource.gallery);
        case _Attach.camera:
          await _pick(ImageSource.camera);
        case _Attach.serverHistory:
          await _fromHistory(server: true);
        case _Attach.phoneHistory:
          await _fromHistory(server: false);
      }
    } on Exception {
      _say('Не удалось открыть фото или историю');
    }
  }

  Future<void> _pick(ImageSource source) async {
    final file = await ImagePicker().pickImage(source: source, imageQuality: 88, maxWidth: 1600);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    if (await _confirm(Image.memory(bytes, height: 220))) await _sendPhoto(bytes);
  }

  Future<void> _fromHistory({required bool server}) async {
    final HistoryRepository repository = server
        ? ServerHistoryRepository(ref.read(apiClientProvider))
        : ref.read(localHistoryStoreProvider);
    final result = await repository.page();
    final entries = result.fold<List<HistoryEntry>?>((value) => value, (failure) {
      _say(failure.message);
      return null;
    });
    if (entries == null || !mounted) return;
    if (entries.isEmpty) {
      _say('История пуста');
      return;
    }
    String title(HistoryEntry entry) => entry.conditionId == null
        ? '${_crops[entry.cropId] ?? entry.cropId}, без результата'
        : _resultLine(entry.cropId, entry.conditionId!, entry.probability);
    String date(HistoryEntry entry) => DateFormat('dd.MM.yyyy HH:mm').format(entry.createdAt.toLocal());
    final entry = await showModalBottomSheet<HistoryEntry>(
      context: context,
      builder: (sheet) => SafeArea(
        child: ListView(
          children: [
            for (final item in entries)
              ListTile(
                leading: item.imagePath == null
                    ? const Icon(Icons.eco_outlined)
                    : Image.file(File(item.imagePath!), width: 48, height: 48, fit: BoxFit.cover),
                title: Text(title(item)),
                subtitle: Text(date(item)),
                onTap: () => Navigator.of(sheet).pop(item),
              ),
          ],
        ),
      ),
    );
    if (entry == null || !mounted) return;
    if (server) {
      if (await _confirm(Text('${title(entry)}\n${date(entry)}'))) {
        await _submit(
          (text, replyTo) => ref.read(apiClientProvider).postJson(
            '$_base/shares',
            {'observation_id': entry.id, 'text': text, 'reply_to': replyTo},
          ),
        );
      }
      return;
    }
    final path = entry.imagePath;
    if (path == null) return;
    final bytes = await File(path).readAsBytes();
    if (!mounted) return;
    if (await _confirm(Column(children: [Image.memory(bytes, height: 200), Text(title(entry))]))) {
      await _sendPhoto(bytes, entry: entry);
    }
  }

  Future<void> _showProfile(Map<String, dynamic> message) async {
    try {
      final profile = await ref.read(apiClientProvider).get('/v1/communities/profiles/${message['author_id']}');
      if (!mounted) return;
      final lines = [
        for (final (key, label) in const [('city', 'Откуда'), ('crops', 'Выращивает'), ('about', 'О себе')])
          if ((profile[key] as String? ?? '').isNotEmpty) '$label: ${profile[key]}',
      ];
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: Text('${message['author']}'),
          content: Text(lines.isEmpty ? 'Участник пока не рассказал о себе.' : lines.join('\n\n')),
        ),
      );
    } catch (_) {
      _say('Не удалось открыть профиль');
    }
  }

  Future<void> _actions(Map<String, dynamic> message) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.reply),
              title: const Text('Ответить'),
              onTap: () => Navigator.of(sheet).pop('reply'),
            ),
            if (message['mine'] == true)
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded),
                title: const Text('Удалить'),
                onTap: () => Navigator.of(sheet).pop('delete'),
              ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (choice == 'reply') setState(() => _replyTo = message);
    if (choice == 'delete') await _delete(message);
  }

  Future<void> _delete(Map<String, dynamic> message) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Удалить сообщение?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialog).pop(false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.of(dialog).pop(true), child: const Text('Удалить')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(apiClientProvider).delete('$_base/messages/${message['id']}');
      if (mounted && _replyTo?['id'] == message['id']) setState(() => _replyTo = null);
      await _load();
    } catch (_) {
      _say('Не удалось удалить');
    }
  }

  Widget _bubble(Map<String, dynamic> m) {
    final mine = m['mine'] == true;
    final text = m['text'] as String? ?? '';
    final condition = m['condition_id'] as String?;
    final reply = m['reply'] as Map<String, dynamic>?;
    final created = DateTime.tryParse(m['created_at'] as String? ?? '')?.toLocal();
    final token = ref.read(tokenHolderProvider).value;
    final url = '${ref.read(apiOriginProvider)}$_base/messages/${m['id']}/photo';
    return Align(
      key: ValueKey(m['id']),
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 300),
        child: GestureDetector(
          onLongPress: () => _actions(m),
          // Swipe left to reply, as in messengers.
          onHorizontalDragEnd: (drag) {
            if ((drag.primaryVelocity ?? 0) < -200) setState(() => _replyTo = m);
          },
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    onTap: () => _showProfile(m),
                    child: Text(
                      mine ? '${m['author']} (вы)' : '${m['author']}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  if (reply != null)
                    Container(
                      margin: const EdgeInsets.only(top: 6),
                      padding: const EdgeInsets.only(left: 8),
                      decoration: BoxDecoration(
                        border: Border(left: BorderSide(width: 3, color: Theme.of(context).colorScheme.primary)),
                      ),
                      child: Text(
                        '${reply['author']}\n${reply['text']}'.trim(),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  if (m['has_photo'] == true) ...[
                    const SizedBox(height: 6),
                    SizedBox(
                      width: 280,
                      height: 220,
                      child: Image.network(
                        url,
                        headers: {if (token != null) 'Authorization': 'Bearer $token'},
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Center(child: Text('Фото не загрузилось')),
                      ),
                    ),
                  ],
                  if (condition != null) ...[
                    const SizedBox(height: 6),
                    Text(_resultLine(m['crop_id'] as String?, condition, m['probability'] as num?)),
                    Text(
                      m['source'] == 'phone'
                          ? 'Модель на телефоне. Это гипотеза, не диагноз.'
                          : 'Серверная модель. Это гипотеза, не диагноз.',
                      style: const TextStyle(fontSize: 11),
                    ),
                  ],
                  if (text.isNotEmpty) ...[const SizedBox(height: 4), Text(text)],
                  if (created != null)
                    Text(DateFormat('dd.MM HH:mm').format(created), style: const TextStyle(fontSize: 10)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.name)),
      body: SafeArea(
        child: Column(
          children: [
            if (_offline) const Text('Нет связи с сервером'),
            Expanded(
              child: ListView.builder(
                reverse: true,
                padding: const EdgeInsets.all(12),
                itemCount: _items.length,
                itemBuilder: (context, index) => _bubble(_items[_items.length - 1 - index]),
              ),
            ),
            if (_sending) const LinearProgressIndicator(minHeight: 2),
            if (_replyTo case final target?)
              ListTile(
                dense: true,
                leading: const Icon(Icons.reply),
                title: Text('${target['author']}'),
                subtitle: Text(
                  (target['text'] as String? ?? '').isEmpty ? 'Фото' : '${target['text']}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: IconButton(
                  tooltip: 'Отменить ответ',
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => _replyTo = null),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Прикрепить',
                    onPressed: _sending ? null : _attach,
                    icon: const Icon(Icons.attach_file),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _input,
                      maxLength: 1000,
                      decoration: const InputDecoration(hintText: 'Сообщение', counterText: ''),
                      onSubmitted: (_) => _sendText(),
                    ),
                  ),
                  TextButton(onPressed: _sending ? null : _sendText, child: const Text('Отправить')),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
