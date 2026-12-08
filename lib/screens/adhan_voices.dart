import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/settings.dart';
import '../services/audio.dart';
import '../services/notify.dart';
import '../theme.dart';
import '../widgets/ico.dart';
import 'more.dart';

Future<CustomVoice?> pickCustomAdhan({bool fajr = false}) async {
  final files = await FilePicker.pickFiles(type: FileType.audio);
  if (files.isEmpty || files.first.path == null) return null;
  final source = File(files.first.path!);
  if (await source.length() == 0) throw const FormatException('Empty audio file');
  final id = 'my_${DateTime.now().microsecondsSinceEpoch}';
  final destination = await localFile(id);
  await source.copy(destination.path);
  final name = files.first.name.replaceAll(RegExp(r'\.\w+$'), '');
  return CustomVoice(id, name, destination.path, fajr: fajr);
}

/// أصوات الأذان: from your phone, bundled with the app, and more to download — with preview.
class AdhanVoicesScreen extends StatefulWidget {
  const AdhanVoicesScreen({super.key});
  @override
  State<AdhanVoicesScreen> createState() => _AdhanVoicesScreenState();
}

class _AdhanVoicesScreenState extends State<AdhanVoicesScreen> {
  final player = AudioPlayer();
  String? playing;
  bool fajrTab = false;
  final Map<String, double> progress = {};

  @override
  void initState() {
    super.initState();
    player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => playing = null);
    });
  }

  @override
  void dispose() {
    player.dispose();
    super.dispose();
  }

  String get selected => fajrTab ? Settings.I.fajrVoice : Settings.I.adhanVoice;

  Future<void> _select(String id) async {
    HapticFeedback.selectionClick();
    final s = Settings.I;
    setState(() => fajrTab ? s.fajrVoice = id : s.adhanVoice = id);
    await s.save();
    try {
      await Notify.rescheduleAll();
    } catch (_) {}
  }

  Future<void> _play(String key, Future<Source?> Function() src) async {
    if (playing == key) {
      await player.stop();
      setState(() => playing = null);
      return;
    }
    setState(() => playing = key);
    final s = await src();
    if (s == null) {
      setState(() => playing = null);
      return;
    }
    await player.stop();
    await player.play(s);
  }

  Future<void> _pickFile() async {
    try {
      final voice = await pickCustomAdhan(fajr: fajrTab);
      if (!mounted || voice == null) return;
      Settings.I.customVoices.add(voice);
      await _assign(voice);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّر حفظ ملف الأذان.')));
    }
  }

  Future<void> _assign(CustomVoice voice) async {
    const prayers = [Prayer.fajr, Prayer.dhuhr, Prayer.asr, Prayer.maghrib, Prayer.isha];
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
              title: const Text('الأذان الكامل لكل الصلوات'),
              subtitle: const Text('يشمل الفجر ويفعّل الأذان الكامل لكل صلاة'),
              onTap: () => Navigator.pop(context, 'all'),
            ),
            for (final prayer in prayers)
              ListTile(
                title: Text('أذان ${prayerNames[prayer]}'),
                onTap: () => Navigator.pop(context, prayer.name),
              ),
          ]),
        ),
      ),
    );
    final s = Settings.I;
    if (choice != null) {
      final prayer = choice == 'all' ? null : prayers.firstWhere((p) => p.name == choice);
      s.useFullAdhan(voice.id, prayer: prayer);
    }
    await s.save();
    if (choice != null) await Notify.rescheduleAll();
    if (mounted) setState(() {});
  }

  Future<void> _download(RemoteAdhan a) async {
    setState(() => progress[a.id] = 0.01);
    final f = await download(a.id, a.url, progress: (p) {
      if (mounted) setState(() => progress[a.id] = p);
    });
    progress.remove(a.id);
    if (f == null) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: SK.plum, content: Text('التحميل ماكملش، اتأكد من النت', style: SK.t(13))));
      setState(() {});
      return;
    }
    Settings.I.customVoices.add(CustomVoice(a.id, a.title, f.path, fajr: a.fajr));
    await _select(a.id);
  }

  Future<void> _remove(CustomVoice v) async {
    final s = Settings.I;
    s.customVoices.removeWhere((e) => e.id == v.id);
    if (s.adhanVoice == v.id) s.adhanVoice = 'adhan_alafasy';
    if (s.fajrVoice == v.id) s.fajrVoice = 'fajr_makkah';
    for (final alert in s.alerts.values) {
      if (alert.voice == v.id) alert.voice = null;
    }
    try {
      await File(v.path).delete();
    } catch (_) {}
    await s.save();
    await Notify.rescheduleAll();
    setState(() {});
  }

  Widget _tile({required String id, required String title, required String sub, required Widget trailing, VoidCallback? onTap}) {
    final sel = selected == id;
    return InkWell(
      onTap: onTap ?? () => _select(id),
      child: Container(
        constraints: const BoxConstraints(minHeight: 62),
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 22,
            height: 22,
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: sel ? SK.lilac : Colors.white38, width: sel ? 6 : 1.5)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: SK.t(15, w: sel ? FontWeight.w500 : FontWeight.w400)), if (sub.isNotEmpty) Text(sub, style: SK.t(11.5, c: SK.text3))])),
          trailing,
        ]),
      ),
    );
  }

  Widget _group(String label, List<Widget> rows) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.fromLTRB(8, 16, 8, 6), child: Text(label, style: SK.t(12, c: SK.candle))),
        Glass(
          radius: 22,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Column(children: [
            for (var i = 0; i < rows.length; i++) Container(decoration: BoxDecoration(border: i < rows.length - 1 ? const Border(bottom: BorderSide(color: SK.sep)) : null), child: rows[i]),
          ]),
        ),
      ]);

  IconButton _playBtn(String key, Future<Source?> Function() src) => IconButton(
        onPressed: () => _play(key, src),
        icon: Ico(playing == key ? 'pause' : 'play', size: 19, color: SK.candle),
      );

  @override
  Widget build(BuildContext context) {
    final s = Settings.I;
    final bundled = voices.where((v) => v.id != 'adhan_short' && v.fajr == fajrTab).toList();
    final mine = s.customVoices.where((v) => v.fajr == fajrTab || !v.id.startsWith('dl')).toList();
    final catalog = adhanCatalog.where((a) => a.fajr == fajrTab && !s.customVoices.any((v) => v.id == a.id)).toList();

    return FeaturePage(
      title: 'أصوات الأذان',
      image: 'assets/bg/isha.jpg',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(14)),
          child: Row(children: [
            for (final (i, l) in [(false, 'أذان الصلوات'), (true, 'أذان الفجر')])
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => fajrTab = i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: fajrTab == i ? kGlassOn : Colors.transparent, borderRadius: BorderRadius.circular(11), border: Border.all(color: fajrTab == i ? kGlassOnEdge : Colors.transparent)),
                    child: Text(l, style: SK.t(13.5, w: fajrTab == i ? FontWeight.w600 : FontWeight.w400, c: fajrTab == i ? SK.pearl : SK.text2)),
                  ),
                ),
              ),
          ]),
        ),
        _group('أصوات من الهاتف', [
          _tile(id: '_pick', title: 'اختر الأذان من الملفات', sub: 'أي ملف صوت على موبايلك', trailing: Ico('folder', size: 20, color: SK.lilac), onTap: _pickFile),
          for (final v in mine)
            _tile(
              id: v.id,
              title: v.title,
              sub: v.id.startsWith('dl') ? 'متحمّل' : 'من موبايلك · اختار الصلوات',
              onTap: () => _assign(v),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                _playBtn(v.id, () async => DeviceFileSource(v.path)),
                IconButton(onPressed: () => _remove(v), icon: const Ico('trash', size: 18, color: SK.text3)),
              ]),
            ),
        ]),
        _group('أصوات من البرنامج', [
          for (final v in bundled) _tile(id: v.id, title: v.title, sub: v.origin, trailing: _playBtn(v.id, () async => (await NativeFiles.rawFile(v.id)).let(DeviceFileSource.new))),
        ]),
        _group('تنزيل المزيد من الأصوات', [
          for (final a in catalog)
            _tile(
              id: a.id,
              title: a.title,
              sub: a.origin,
              onTap: progress.containsKey(a.id) ? () {} : () => _download(a),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                _playBtn(a.id, () async => UrlSource(a.url)),
                progress.containsKey(a.id)
                    ? SizedBox(width: 40, height: 24, child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(value: progress[a.id], strokeWidth: 2.4, color: SK.lilac))))
                    : IconButton(onPressed: () => _download(a), icon: Ico('download', size: 19, color: SK.lilac)),
              ]),
            ),
        ]),
        const SizedBox(height: 16),
        PearlButton('جرّب الأذان المختار بعد دقيقة', onTap: () async {
          await Notify.testInOneMinute(prayer: fajrTab ? Prayer.fajr : Prayer.maghrib);
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: SK.plum, content: Text('اقفل الشاشة واستنى دقيقة', style: SK.t(13))));
        }),
      ]),
    );
  }
}

extension _Let<T> on T? {
  R? let<R>(R Function(T) f) => this == null ? null : f(this as T);
}
