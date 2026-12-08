import 'package:material_ui/material_ui.dart';

import '../data/settings.dart';
import '../data/supplication_audio.dart';
import '../services/audio.dart';
import '../theme.dart';
import 'adhan_voices.dart';

/// Ready recordings can be previewed online. A selected alarm recording is saved locally.
class LocalVoiceList extends StatefulWidget {
  const LocalVoiceList({
    super.key,
    required this.voices,
    required this.onChange,
    this.ready = const [],
    this.bundled,
    this.selection,
    this.onSelect,
  });

  final List<CustomVoice> voices;
  final List<SupplicationRecording> ready;
  final ({String id, String title})? bundled;
  final Future<void> Function() onChange;
  final String? selection;
  final ValueChanged<String>? onSelect;

  @override
  State<LocalVoiceList> createState() => _LocalVoiceListState();
}

class _LocalVoiceListState extends State<LocalVoiceList> {
  final _previewed = <String>{};
  bool _importing = false;
  String? _saving;

  Future<void> _add() async {
    setState(() => _importing = true);
    try {
      final voice = await pickCustomAdhan();
      if (voice == null) return;
      widget.voices.add(voice);
      await widget.onChange();
    } catch (_) {
      if (mounted) _message('تعذّر حفظ الملف الصوتي.');
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  void _message(String message) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );

  String _key(String id) => 'local-voice:$id';

  Future<void> _play(String id, {String url = '', String? filePath}) async {
    final key = _key(id);
    final stopping = Listen.now.value == key;
    await Listen.toggle(key, url, filePath: filePath);
    if (!mounted || stopping) return;
    if (Listen.now.value == key) {
      setState(() => _previewed.add(id));
    } else {
      _message('تعذّر تشغيل التسجيل.');
    }
  }

  Future<void> _playBundled(String id) async {
    final path = await NativeFiles.rawFile(id);
    if (!mounted) return;
    if (path == null) {
      _message('تعذّر تشغيل التسجيل.');
      return;
    }
    await _play(id, filePath: path);
  }

  Future<void> _selectReady(SupplicationRecording recording) async {
    final id = recording.id;
    if (_saving != null) return;
    setState(() => _saving = id);
    try {
      final key = _key(id);
      var file = await localFile(key);
      if (!await file.exists()) {
        final downloaded = await download(key, recording.url);
        if (downloaded == null) {
          if (mounted) _message('تعذّر تنزيل التسجيل. جرّب تاني.');
          return;
        }
        file = downloaded;
      }
      if (!mounted) return;
      if (!widget.voices.any((voice) => voice.id == id)) {
        widget.voices.add(CustomVoice(id, recording.title, file.path));
      }
      widget.onSelect!(id);
    } catch (_) {
      if (mounted) _message('تعذّر حفظ التسجيل. جرّب تاني.');
    } finally {
      if (mounted) setState(() => _saving = null);
    }
  }

  Widget _recording({
    required String id,
    required String title,
    required String? source,
    required String? playing,
    required VoidCallback play,
    required VoidCallback? select,
  }) {
    final status = _saving == id
        ? 'جارٍ تنزيل الصوت…'
        : widget.selection == id
            ? 'الصوت المختار'
            : _previewed.contains(id) ? 'اضغط لاختيار الصوت' : 'اسمعه قبل ما تختاره';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title, style: SK.t(14)),
      subtitle: source == null && select == null
          ? null
          : Text(
              [if (source != null) source, if (select != null) status].join(' · '),
              style: SK.t(12, c: SK.text2),
            ),
      onTap: select == null ? play : _previewed.contains(id) && _saving == null ? select : null,
      trailing: IconButton(
        tooltip: playing == _key(id) ? 'إيقاف' : 'استمع',
        onPressed: play,
        icon: Icon(playing == _key(id) ? Icons.stop : Icons.play_arrow),
      ),
    );
  }

  @override
  void dispose() {
    if ((Listen.now.value?.startsWith('local-voice:') ?? false)) {
      Listen.stop();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String?>(
        valueListenable: Listen.now,
        builder: (_, playing, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.bundled case final voice?)
              _recording(
                id: voice.id,
                title: voice.title,
                source: 'الصوت الافتراضي',
                playing: playing,
                play: () => _playBundled(voice.id),
                select: widget.onSelect == null ? null : () => widget.onSelect!(voice.id),
              ),
            for (final voice in widget.ready)
              _recording(
                id: voice.id,
                title: voice.title,
                source: voice.source,
                playing: playing,
                play: () => _play(voice.id, url: voice.url),
                select: widget.onSelect == null ? null : () => _selectReady(voice),
              ),
            for (final voice in widget.voices.where((voice) => !widget.ready.any((ready) => ready.id == voice.id)))
              _recording(
                id: voice.id,
                title: voice.title,
                source: null,
                playing: playing,
                play: () => _play(voice.id, filePath: voice.path),
                select: widget.onSelect == null ? null : () => widget.onSelect!(voice.id),
              ),
            TextButton.icon(
              onPressed: _importing ? null : _add,
              icon: const Icon(Icons.add),
              label: Text(_importing ? 'جارٍ تجهيز الملف…' : 'أضف تسجيلًا من جهازك'),
            ),
          ],
        ),
      );
}
