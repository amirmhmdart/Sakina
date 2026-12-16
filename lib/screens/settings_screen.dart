import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/prayer.dart';
import '../data/mushaf.dart';
import '../data/numbers.dart';
import '../data/quran.dart' show minWord;
import '../data/settings.dart';
import '../services/audio.dart';
import '../services/location.dart';
import '../services/notify.dart';
import '../services/wear.dart';
import '../services/side.dart';
import '../services/updates.dart' show kPlayStore;
import '../theme.dart';
import '../widgets/sky_scenes.dart';
import '../widgets/live_sky.dart';
import '../widgets/ico.dart';
import 'adhan_screen.dart';
import 'adhan_voices.dart';
import 'hisn.dart' show DhikrStyleSheet;
import 'more.dart';
import 'onboarding.dart';

Future<void> _apply() async {
  await Settings.I.save();
  try {
    await Notify.rescheduleAll();
  } catch (_) {}
}

Widget _group(List<Widget> rows) => Glass(
      radius: 22,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(children: [
        for (var i = 0; i < rows.length; i++)
          Container(decoration: BoxDecoration(border: i < rows.length - 1 ? const Border(bottom: BorderSide(color: SK.sep)) : null), child: rows[i]),
      ]),
    );

/// «نزّل المصحف كله»: the printed mushaf's page fonts, so it reads without internet anywhere.
class _MushafDownload extends StatefulWidget {
  const _MushafDownload();
  @override
  State<_MushafDownload> createState() => _MushafDownloadState();
}

class _MushafDownloadState extends State<_MushafDownload> {
  int saved = 0;

  @override
  void initState() {
    super.initState();
    _count();
    Mushaf.progress.addListener(_count);
  }

  void _count() => Mushaf.saved().then((n) => mounted ? setState(() => saved = n) : null);

  @override
  void dispose() {
    Mushaf.progress.removeListener(_count);
    super.dispose();
  }

  Future<void> _go() async {
    if (Mushaf.progress.value != null) return Mushaf.stopAll();
    final ok = await Mushaf.startAll();
    if (!ok && mounted && saved < 604) ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: SK.plum, content: Text('النت فصل في النص، دوس تاني يكمّل من مكانه', style: SK.t(13))));
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int?>(
        valueListenable: Mushaf.progress,
        builder: (_, done, _) {
          final all = saved >= 604;
          final running = done != null;
          return InkWell(
            onTap: all ? null : _go,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(all ? 'المصحف كله على موبايلك' : (running ? 'بننزّل المصحف… $done من 604' : 'نزّل المصحف كله'), style: SK.t(15)),
                    Text(
                      all ? 'بيفتح من غير نت في أي مكان' : (running ? 'دوس توقّف، وتكمّل بعدين من مكانك' : 'حوالي 150 ميجا مرة واحدة، عشان يفتح من غير نت. اللي عندك دلوقتي: $saved صفحة'),
                      style: SK.t(11.5, c: SK.text3),
                    ),
                    if (running) ...[
                      const SizedBox(height: 8),
                      ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: done / 604, minHeight: 4, color: skyAccent(), backgroundColor: Colors.white.withValues(alpha: 0.08))),
                    ],
                  ]),
                ),
                const SizedBox(width: 10),
                Ico(all ? 'check' : (running ? 'pause' : 'download'), size: 20, color: all ? SK.candle : SK.lilac),
              ]),
            ),
          );
        },
      );
}

/// A voice for one prayer: «زي باقي الصلوات» (returns '') or one of the voices, the phone's own included.
Future<String?> _pickVoice(BuildContext context, bool fajr, String? now) => showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final list = [
          for (final v in voices)
            if (v.id != 'adhan_short' && (fajr || !v.fajr)) (v.id, v.title),
          for (final v in Settings.I.customVoices) (v.id, v.title),
        ];
        Widget row(String id, String title) => ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(title, style: SK.t(15, c: (now ?? '') == id ? SK.candle : SK.pearl)),
              trailing: (now ?? '') == id ? Ico('check', size: 18, color: SK.candle) : null,
              onTap: () => Navigator.pop(ctx, id),
            );
        return Sheet(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.7),
            child: ListView(shrinkWrap: true, children: [
              row('', 'زي باقي الصلوات'),
              for (final (id, t) in list) row(id, t),
            ]),
          ),
        );
      },
    );

Widget _label(String t) => Padding(padding: const EdgeInsets.fromLTRB(8, 14, 8, 6), child: Text(t, style: SK.t(12, c: SK.text3)));

Widget _switch(String title, String sub, bool v, ValueChanged<bool> on) => SizedBox(
      height: 62,
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [Text(title, style: SK.t(15)), if (sub.isNotEmpty) Text(sub, style: SK.t(11.5, c: SK.text3))])),
        Switch(value: v, onChanged: (x) {
          HapticFeedback.selectionClick();
          on(x);
        }, activeTrackColor: SK.lilacDeep, activeThumbColor: Colors.white),
      ]),
    );

Widget _seg(List<String> labels, int sel, ValueChanged<int> on) => Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                on(i);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: sel == i ? kGlassOn : Colors.transparent, borderRadius: BorderRadius.circular(10), border: Border.all(color: sel == i ? kGlassOnEdge : Colors.transparent)),
                child: Text(labels[i], style: SK.t(12.5, w: sel == i ? FontWeight.w600 : FontWeight.w400, c: sel == i ? SK.pearl : SK.text2)),
              ),
            ),
          ),
      ]),
    );

/// Adhan & iqama per prayer, reminders, voices: the depth of AlMosaly's alert settings, organised.
class AlertsSettings extends StatefulWidget {
  const AlertsSettings({super.key});
  @override
  State<AlertsSettings> createState() => _AlertsSettingsState();
}

class _AlertsSettingsState extends State<AlertsSettings> {
  /// «صوت من عندك» for the alert before the adhan: the file is copied into the app, so it still
  /// rings if the original is moved or deleted.
  Future<void> _pickPreSound() async {
    final files = await FilePicker.pickFiles(type: FileType.audio);
    if (files.isEmpty || files.first.path == null) return;
    final dest = await localFile('pre_${DateTime.now().millisecondsSinceEpoch}');
    await File(files.first.path!).copy(dest.path);
    Settings.I.preSoundName = files.first.name.replaceAll(RegExp(r'\.\w+$'), '');
    await _setPreSound(dest.path);
  }

  Future<void> _setPreSound(String? path) async {
    final old = Settings.I.preSound;
    setState(() => Settings.I.preSound = path);
    if (path == null) Settings.I.preSoundName = '';
    await _apply();
    if (old != null && old != path) {
      try {
        File(old).deleteSync();
      } catch (_) {}
    }
  }

  String open = 'fajr';

  @override
  Widget build(BuildContext context) {
    final s = Settings.I;
    return FeaturePage(
      title: 'الأذان والتنبيهات',
      image: 'assets/bg/isha.jpg',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // «فكّرني قبل الأذان» for every prayer at once, up front (it used to hide inside each prayer)
        Builder(builder: (_) {
          const mins = [0, 5, 10, 15, 30];
          final five = [for (final p in [Prayer.fajr, Prayer.dhuhr, Prayer.asr, Prayer.maghrib, Prayer.isha]) s.alerts[p.name]!];
          final same = five.every((a) => a.preMinutes == five.first.preMinutes);
          return _group([
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  const Ico('alarm', size: 17, color: SK.candle),
                  const SizedBox(width: 8),
                  Text('فكّرني قبل الأذان', style: SK.t(15.5)),
                  const Spacer(),
                  if (!same) Text('مختلف لكل صلاة', style: SK.t(11.5, c: SK.text3)),
                ]),
                const SizedBox(height: 4),
                Text('تنبيه هادي قبل كل صلاة، عشان تلحق تتوضّى', style: SK.t(12, c: SK.text3)),
                const SizedBox(height: 10),
                _seg(['لأ', '5 د', '10 د', '15 د', '30 د'], same ? mins.indexOf(five.first.preMinutes).clamp(0, 4) : -1, (i) => setState(() {
                      for (final a in five) {
                        a.preMinutes = mins[i];
                      }
                      _apply();
                    })),
              ]),
            ),
            // the sound of «قبل الأذان»: Sakina's own bell, or a file from the phone
            if (five.any((a) => a.preMinutes > 0)) Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(children: [
                const Ico('bell', size: 16, color: SK.text3),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(s.preSound == null ? 'الصوت: جرس سكينة' : 'الصوت: ${s.preSoundName}', maxLines: 1, overflow: TextOverflow.ellipsis, style: SK.t(13, c: SK.text2)),
                ),
                if (s.preSound != null)
                  TextButton(onPressed: () => _setPreSound(null), child: Text('رجّع الجرس', style: SK.t(12.5, c: SK.text3))),
                TextButton(onPressed: _pickPreSound, child: Text('صوت من عندك', style: SK.t(12.5, c: SK.lilac))),
              ]),
            ),
          ]);
        }),
        const SizedBox(height: 10),
        _group([
          _switch('تنبيه قبل خروج وقت الصلاة', 'بربع ساعة، لو لسه ما علّمتش «صلّيت»', s.endReminder, (v) => setState(() {
                s.endReminder = v;
                _apply();
              })),
          _switch('تنبيه الشروق', 'لما الشمس تطلع ويخلص وقت الفجر', s.sunriseAlert, (v) => setState(() {
                s.sunriseAlert = v;
                _apply();
              })),
        ]),
        const SizedBox(height: 14),
        _group([
          for (final p in [Prayer.fajr, Prayer.dhuhr, Prayer.asr, Prayer.maghrib, Prayer.isha])
            Builder(builder: (_) {
              final a = s.alerts[p.name]!;
              final isOpen = open == p.name;
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                InkWell(
                  onTap: () => setState(() => open = isOpen ? '' : p.name),
                  child: SizedBox(
                    height: 54,
                    child: Row(children: [
                      Text(prayerNames[p]!, style: SK.t(15.5)),
                      const Spacer(),
                      Text('${alertModeNames[a.mode]}${a.preMinutes > 0 ? ' · قبلها ${a.preMinutes}د' : ''}${a.iqama ? ' · إقامة' : ''}', style: SK.t(12.5, c: a.mode == 0 ? SK.text3 : SK.lilac)),
                      const SizedBox(width: 6),
                      AnimatedRotation(turns: isOpen ? -0.25 : 0, duration: const Duration(milliseconds: 250), child: const Ico('fwd', size: 15, color: SK.text3)),
                    ]),
                  ),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  child: !isOpen
                      ? const SizedBox(width: double.infinity)
                      : Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            _seg(alertModeNames, a.mode, (i) => setState(() {
                                  a.mode = i;
                                  _apply();
                                })),
                            const SizedBox(height: 10),
                            Text('تنبيه قبل الأذان', style: SK.t(12, c: SK.text3)),
                            const SizedBox(height: 6),
                            _seg(['لأ', '5 د', '10 د', '15 د', '30 د'], [0, 5, 10, 15, 30].indexOf(a.preMinutes).clamp(0, 4), (i) => setState(() {
                                  a.preMinutes = [0, 5, 10, 15, 30][i];
                                  _apply();
                                })),
                            _switch('تنبيه الإقامة', 'بعد الأذان بـ ${a.iqamaAfter} ${minWord(a.iqamaAfter)}', a.iqama, (v) => setState(() {
                                  a.iqama = v;
                                  _apply();
                                })),
                            if (a.iqama)
                              _seg(['10 د', '15 د', '20 د', '25 د'], [10, 15, 20, 25].indexOf(a.iqamaAfter).clamp(0, 3), (i) => setState(() {
                                    a.iqamaAfter = [10, 15, 20, 25][i];
                                    _apply();
                                  })),
                            // this prayer's own voice and loudness (louder Fajr to wake up, softer the rest)
                            if (a.mode == 3) ...[
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text('صوت أذان ${prayerNames[p]}', style: SK.t(15)),
                                subtitle: Text(a.voice == null ? 'زي باقي الصلوات · ${voiceTitle(p == Prayer.fajr ? s.fajrVoice : s.adhanVoice)}' : voiceTitle(a.voice!), style: SK.t(12, c: SK.lilac)),
                                trailing: const Ico('fwd', size: 16, color: SK.text3),
                                onTap: () async {
                                  final v = await _pickVoice(context, p == Prayer.fajr, a.voice);
                                  if (v == null) return;
                                  setState(() => a.voice = v.isEmpty ? null : v);
                                  _apply();
                                },
                              ),
                              _switch('درجة صوت خاصة', a.volume == null ? 'زي باقي الصلوات' : 'الأذان ده بيطلع بالدرجة دي', a.volume != null, (v) => setState(() {
                                    a.volume = v ? (p == Prayer.fajr ? 1.0 : 0.7) : null;
                                    _apply();
                                  })),
                              if (a.volume != null)
                                Slider(
                                  value: a.volume!.clamp(0.05, 1.0),
                                  min: 0.05,
                                  divisions: 19,
                                  activeColor: SK.lilac,
                                  label: '${(a.volume! * 100).round()}٪',
                                  onChanged: (v) => setState(() => a.volume = v),
                                  onChangeEnd: (_) => _apply(),
                                ),
                            ],
                          ]),
                        ),
                ),
              ]);
            }),
        ]),
        _label('صوت الأذان'),
        _group([
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('أذان الصلوات', style: SK.t(15)),
            subtitle: Text(voiceTitle(s.adhanVoice), style: SK.t(12, c: SK.lilac)),
            trailing: const Ico('fwd', size: 16, color: SK.text3),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdhanVoicesScreen())).then((_) => setState(() {})),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('أذان الفجر', style: SK.t(15)),
            subtitle: Text(voiceTitle(s.fajrVoice), style: SK.t(12, c: SK.lilac)),
            trailing: const Ico('fwd', size: 16, color: SK.text3),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdhanVoicesScreen())).then((_) => setState(() {})),
          ),
          _switch('اهتزاز مع الأذان', 'نبضات طويلة هادية، تعرفها على الساعة من غير ما تبص', s.vibrate, (v) => setState(() {
                s.vibrate = v;
                _apply();
              })),
        ]),
        _label('وقّف الأذان من غير ما تفتح الموبايل'),
        _group([
          _switch('زرار الصوت', 'أي ضغطة على علّي أو وطّي الصوت توقّف الأذان', s.stopByVolume, (v) => setState(() {
                s.stopByVolume = v;
                _apply();
              })),
          _switch('اقلب الموبايل على وشّه', 'تحطه على الترابيزة مقلوب، والأذان يقف', s.stopByFlip, (v) => setState(() {
                s.stopByFlip = v;
                _apply();
              })),
          _switch('هزّ الموبايل', 'هزّة قوية 3 مرات ورا بعض', s.stopByShake, (v) => setState(() {
                s.stopByShake = v;
                _apply();
              })),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
          child: Text('ما بيشتغلوش مع «تحدّي الفجر». والشاشة بتطفي لوحدها بعد ما الأذان يخلص', style: SK.t(11.5, c: SK.text3)),
        ),
        _label('علو الأذان'),
        _group([
          _switch('صوت مستقل عن صوت الموبايل', s.adhanVolume < 0 ? 'دلوقتي ماشي على صوت المنبّه في الموبايل' : 'الأذان بيطلع بالدرجة دي مهما كان صوت الموبايل', s.adhanVolume >= 0, (v) => setState(() {
                s.adhanVolume = v ? 0.8 : -1;
                _apply();
              })),
          if (s.adhanVolume >= 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                const Ico('sound', size: 18, color: SK.text3),
                Expanded(
                  child: Slider(
                    value: s.adhanVolume.clamp(0.05, 1.0),
                    min: 0.05,
                    divisions: 19,
                    activeColor: SK.candle,
                    inactiveColor: Colors.white12,
                    label: '${(s.adhanVolume * 100).round()}٪',
                    onChanged: (v) => setState(() => s.adhanVolume = v),
                    onChangeEnd: (_) => _apply(),
                  ),
                ),
                Text('${(s.adhanVolume.clamp(0.05, 1.0) * 100).round()}٪', style: SK.t(13, c: SK.text2)),
              ]),
            ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('اسمع الأذان بالدرجة دي', style: SK.t(15)),
            subtitle: Text('20 ثانية، بنفس الطريقة اللي هيجيلك بيها في وقته', style: SK.t(11.5, c: SK.text3)),
            trailing: const Ico('play', size: 20, color: SK.candle),
            onTap: () => AdhanNative.preview(s.adhanVoice, s.adhanVolume),
          ),
          _switch('يأذّن حتى والموبايل صامت', 'وفي وضع عدم الإزعاج كمان', s.adhanLoud, (v) => setState(() {
                s.adhanLoud = v;
                _apply();
              })),
          if (s.adhanLoud)
            FutureBuilder<bool>(
              future: AdhanNative.dndGranted(),
              builder: (_, snap) => snap.data == true
                  ? const SizedBox.shrink()
                  : ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('اسمح لسكينة تعدّي وضع عدم الإزعاج', style: SK.t(15)),
                      subtitle: Text('مرة واحدة: فعّل سكينة في الصفحة اللي هتفتح', style: SK.t(11.5, c: SK.text3)),
                      trailing: Ico('fwd', size: 16, color: SK.lilac),
                      onTap: () async {
                        await AdhanNative.dndAccess();
                        setState(() {});
                      },
                    ),
            ),
        ]),
        _label('وقت الصلاة'),
        _group([
          _switch('الموبايل يبقى صامت وقت الصلاة', s.prayerQuiet ? 'بعد الأذان بـ ${s.quietAfter} دقايق، لمدة ${s.quietFor} دقيقة، وبيرجع زي ما كان' : 'لوحده بعد كل أذان، وبيرجع زي ما كان لما الصلاة تخلص', s.prayerQuiet, (v) => setState(() {
                s.prayerQuiet = v;
                _apply();
              })),
          if (s.prayerQuiet) ...[
            FutureBuilder<bool>(
              future: AdhanNative.dndGranted(),
              builder: (_, snap) => snap.data == true
                  ? const SizedBox.shrink()
                  : ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('اسمح لسكينة تخلّي الموبايل صامت', style: SK.t(15, c: SK.candle)),
                      subtitle: Text('أندرويد بيطلب الإذن ده مرة واحدة: فعّل سكينة في الصفحة اللي هتفتح', style: SK.t(11.5, c: SK.text3)),
                      trailing: Ico('fwd', size: 16, color: SK.lilac),
                      onTap: () async {
                        await AdhanNative.dndAccess();
                        setState(() {});
                      },
                    ),
            ),
            Padding(padding: const EdgeInsets.fromLTRB(0, 4, 0, 6), child: Text('يبقى', style: SK.t(12, c: SK.text3))),
            _seg(['صامت', 'هزاز'], s.quietVibrate ? 1 : 0, (i) => setState(() {
                  s.quietVibrate = i == 1;
                  _apply();
                })),
            Padding(padding: const EdgeInsets.fromLTRB(0, 12, 0, 6), child: Text('يبدأ بعد الأذان بـ', style: SK.t(12, c: SK.text3))),
            _seg(['على طول', '5 دقايق', '10 دقايق', '15 دقيقة'], const [0, 5, 10, 15].indexOf(s.quietAfter).clamp(0, 3), (i) => setState(() {
                  s.quietAfter = const [0, 5, 10, 15][i];
                  _apply();
                })),
            Padding(padding: const EdgeInsets.fromLTRB(0, 12, 0, 6), child: Text('لمدة', style: SK.t(12, c: SK.text3))),
            _seg(['15 دقيقة', '25 دقيقة', '40 دقيقة'], const [15, 25, 40].indexOf(s.quietFor).clamp(0, 2), (i) => setState(() {
                  s.quietFor = const [15, 25, 40][i];
                  _apply();
                })),
            Padding(padding: const EdgeInsets.fromLTRB(0, 12, 0, 6), child: Text('صلاة الجمعة', style: SK.t(12, c: SK.text3))),
            _seg(['45 دقيقة', 'ساعة', 'ساعة ونص'], const [45, 60, 90].indexOf(s.quietJumuah).clamp(0, 2), (i) => setState(() {
                  s.quietJumuah = const [45, 60, 90][i];
                  _apply();
                })),
            const SizedBox(height: 10),
          ],
        ]),
        _label('على الشاشة'),
        _group([
          _switch('عدّاد الصلاة القادمة في الإشعارات', 'إشعار ثابت هادي بيعد لحد الأذان', s.ongoingNext, (v) => setState(() {
                s.ongoingNext = v;
                _apply();
              })),
          if (!kPlayStore) _switch('قولّي لما ينزل تحديث جديد', 'سكينة بيبص على GitHub مرتين في اليوم بالكتير، من غير أي بيانات عنك', s.updateCheck, (v) => setState(() {
                s.updateCheck = v;
                s.save();
              })),
        ]),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 8),
              iconColor: SK.text3,
              collapsedIconColor: SK.text3,
              title: Text('إعدادات متقدمة', style: SK.t(13, c: SK.text3)),
              children: [
                Align(alignment: AlignmentDirectional.centerStart, child: Padding(padding: const EdgeInsets.fromLTRB(8, 0, 8, 6), child: Text('نمط صوت الأذان (لو الصوت مش طالع على موبايلك غيّره)', style: SK.t(12, c: SK.text3)))),
                _seg(['منبّه', 'إشعار', 'وسائط'], s.adhanStream, (i) => setState(() {
                      s.adhanStream = i;
                      _apply();
                    })),
              ],
            ),
          ),
        ),
        _label('التذكيرات'),
        _group([
          _switch('أذكار الصباح', 'بعد الفجر بحوالي 25 دقيقة · بتختفي لو قريتها', s.morningReminder, (v) => setState(() {
                s.morningReminder = v;
                _apply();
              })),
          _switch('أذكار المساء', 'بعد العصر بنص ساعة · بتختفي لو قريتها', s.eveningReminder, (v) => setState(() {
                s.eveningReminder = v;
                _apply();
              })),
          _switch('سورة الكهف', 'الجمعة، قبل الصلاة بساعتين', s.kahfReminder, (v) => setState(() {
                s.kahfReminder = v;
                _apply();
              })),
          _switch('آخر ساعة من الجمعة', 'قبل المغرب، ساعة الإجابة', s.fridayHour, (v) => setState(() {
                s.fridayHour = v;
                _apply();
              })),
          _switch('وِرد الختمة', 'بعد العشاء، لو لسه مخلّصتش ورد النهارده', s.wirdReminder, (v) => setState(() {
                s.wirdReminder = v;
                _apply();
              })),
          _switch('المناسبات', 'عرفة، عاشوراء، رمضان، العيد، الأيام البيض', s.occasionReminder, (v) => setState(() {
                s.occasionReminder = v;
                _apply();
              })),
        ]),
        _label('الهدوء'),
        _group([
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('أقصى عدد تذكيرات في اليوم', style: SK.t(15)),
              Text('الأذان مش محسوب، وبيوصل دايمًا', style: SK.t(11.5, c: SK.text3)),
              const SizedBox(height: 10),
              _seg(['2', '3', '4', '6'], const [2, 3, 4, 6].indexOf(s.dailyCap).clamp(0, 3), (i) => setState(() {
                    s.dailyCap = const [2, 3, 4, 6][i];
                    _apply();
                  })),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('ساعات الهدوء', style: SK.t(15)),
              Text('من الساعة دي لحد الفجر: مفيش غير الأذان', style: SK.t(11.5, c: SK.text3)),
              const SizedBox(height: 10),
              _seg(['9 م', '10 م', '11 م', '12 ص'], const [21, 22, 23, 24].indexOf(s.quietFrom ~/ 60).clamp(0, 3), (i) => setState(() {
                    s.quietFrom = const [21, 22, 23, 24][i] * 60;
                    _apply();
                  })),
            ]),
          ),
          _switch('البسملة وانت بتفتح سكينة', 'بصوت المنشاوي · مش بتشتغل والموبايل صامت أو هزاز', s.openChime, (v) => setState(() {
                s.openChime = v;
                s.save();
                if (v) NativeFiles.chime();
              })),
        ]),
        _label('حل مشاكل الأذان لبعض الأجهزة'),
        _group([
          ListTile(contentPadding: EdgeInsets.zero, title: Text('تشغيل سكينة في الخلفية', style: SK.t(15)), subtitle: Text('من غير توفير بطارية · Samsung: Never sleeping apps', style: SK.t(11.5, c: SK.text3)), trailing: Ico('battery', size: 20, color: SK.lilac), onTap: Notify.requestBattery),
          ListTile(contentPadding: EdgeInsets.zero, title: Text('التشغيل التلقائي', style: SK.t(15)), subtitle: Text('Xiaomi / Oppo / Huawei: اسمح لسكينة تشتغل لوحدها', style: SK.t(11.5, c: SK.text3)), trailing: Ico('loop', size: 20, color: SK.lilac), onTap: NativeFiles.openAutostart),
          ListTile(contentPadding: EdgeInsets.zero, title: Text('منبّه في الثانية بالظبط', style: SK.t(15)), subtitle: Text('Alarms & reminders', style: SK.t(11.5, c: SK.text3)), trailing: Ico('alarm', size: 20, color: SK.lilac), onTap: Notify.requestExactAlarms),
          ListTile(contentPadding: EdgeInsets.zero, title: Text('شاشة الأذان فوق القفل', style: SK.t(15)), trailing: Ico('sound', size: 20, color: SK.lilac), onTap: Notify.requestFullScreen),
          ListTile(contentPadding: EdgeInsets.zero, title: Text('الإشعارات', style: SK.t(15)), trailing: Ico('bell', size: 20, color: SK.lilac), onTap: Notify.requestNotifications),
        ]),
        const SizedBox(height: 16),
        GlassButton('جرّب كل الإشعارات (شكلها وصوتها)', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotifyPreviewScreen()))),
        const SizedBox(height: 8),
        PearlButton('جرّب الأذان دلوقتي', onTap: () async {
          await Notify.testAdhan();
          if (!context.mounted) return;
          Navigator.push(context, MaterialPageRoute(builder: (_) => const AdhanScreen(prayer: 'maghrib')));
        }),
        const SizedBox(height: 8),
        GlassButton('جرّب الإشعار بعد دقيقة (اقفل الشاشة)', onTap: () async {
          await Notify.testInOneMinute();
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: SK.plum, content: Text('اقفل الشاشة واستنى دقيقة', style: SK.t(13))));
        }),
      ]),
    );
  }
}

class CalcSettings extends StatefulWidget {
  const CalcSettings({super.key});
  @override
  State<CalcSettings> createState() => _CalcSettingsState();
}

class _CalcSettingsState extends State<CalcSettings> {
  Widget _stepper(String title, double? v, double min, double max, void Function(double?) set) => SizedBox(
        height: 54,
        child: Row(children: [
          Expanded(child: Text(title, style: SK.t(14.5))),
          IconButton(onPressed: () => setState(() {
                final n = ((v ?? (min + max) / 2) - 0.5);
                set(n < min ? null : n);
                _apply();
              }), icon: const Ico('minus', size: 16)),
          SizedBox(width: 64, child: Text(v == null ? 'الطريقة' : '${v.toStringAsFixed(1)}°', textAlign: TextAlign.center, style: SK.t(14))),
          IconButton(onPressed: () => setState(() {
                set(((v ?? (min + max) / 2) + 0.5).clamp(min, max));
                _apply();
              }), icon: Ico('plus', size: 16, color: SK.lilac)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final s = Settings.I;
    final t = PrayerEngine.today().times;
    return FeaturePage(
      title: 'الحساب والمواقيت',
      image: 'assets/bg/dhuhr.jpg',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Glass(
          radius: 22,
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('مواقيت النهارده على ${s.city}', style: SK.t(12, c: SK.lilac)),
            const SizedBox(height: 6),
            Wrap(spacing: 14, runSpacing: 4, children: [
              for (final p in Prayer.values) Text('${prayerNames[p]} ${fmtTime(t[p]!)}', style: SK.t(12.5, c: SK.text2)),
            ]),
            const SizedBox(height: 6),
            Text('${s.lat.toStringAsFixed(4)}, ${s.lng.toStringAsFixed(4)} · المنطقة الزمنية UTC${DateTime.now().timeZoneOffset.isNegative ? '-' : '+'}${DateTime.now().timeZoneOffset.inHours.abs()}${DateTime.now().timeZoneOffset.inMinutes % 60 == 0 ? '' : ':${two(DateTime.now().timeZoneOffset.inMinutes.abs() % 60)}'}', style: SK.t(11, c: SK.text3)),
          ]),
        ),
        const SizedBox(height: 8),
        GlassButton('اختار الطريقة المعتمدة في بلدي تلقائي', onTap: () async {
          final m = await Loc.methodAt(s.lat, s.lng);
          setState(() => s.method = m);
          _apply();
        }),
        _label('طريقة الحساب'),
        _group([
          for (final e in methods.entries)
            RadioListTile<String>(
              contentPadding: EdgeInsets.zero,
              value: e.key,
              groupValue: s.method,
              activeColor: SK.lilac,
              title: Text(e.value, style: SK.t(14.5)),
              onChanged: (v) => setState(() {
                s.method = v!;
                _apply();
              }),
            ),
        ]),
        _label('العصر'),
        _seg(['الجمهور (شافعي)', 'حنفي'], s.hanafiAsr ? 1 : 0, (i) => setState(() {
              s.hanafiAsr = i == 1;
              _apply();
            })),
        _label('تعديل يدوي بالدقيقة (عشان يطابق مسجدك)'),
        _group([
          for (final p in [Prayer.fajr, Prayer.sunrise, Prayer.dhuhr, Prayer.asr, Prayer.maghrib, Prayer.isha])
            SizedBox(
              height: 54,
              child: Row(children: [
                SizedBox(width: 70, child: Text(prayerNames[p]!, style: SK.t(15))),
                Text(fmtTime(t[p]!), style: SK.t(12.5, c: SK.text3)),
                const Spacer(),
                IconButton(onPressed: () => setState(() {
                      s.offsets[p.name] = (s.offsets[p.name] ?? 0) - 1;
                      _apply();
                    }), icon: const Ico('minus', size: 16)),
                SizedBox(width: 34, child: Text('${s.offsets[p.name] ?? 0}', textAlign: TextAlign.center, style: SK.t(15))),
                IconButton(onPressed: () => setState(() {
                      s.offsets[p.name] = (s.offsets[p.name] ?? 0) + 1;
                      _apply();
                    }), icon: Ico('plus', size: 16, color: SK.lilac)),
              ]),
            ),
        ]),
        _label('التوقيت الصيفي (لو ساعة موبايلك مش متظبطة لوحدها)'),
        _seg(['-1 ساعة', 'تلقائي', '+1 ساعة'], s.dstShift + 1, (i) => setState(() {
              s.dstShift = i - 1;
              _apply();
            })),
        _label('طريقة حساب الأماكن القطبية (فوق خط عرض 48)'),
        _seg(highLatNames.values.toList(), highLatNames.keys.toList().indexOf(s.highLat).clamp(0, 3), (i) => setState(() {
              s.highLat = highLatNames.keys.elementAt(i);
              _apply();
            })),
        _label('زوايا متقدمة (سيبها فاضية عشان تتبع الطريقة)'),
        _group([
          _stepper('زاوية الفجر', s.fajrAngle, 15, 20, (v) => s.fajrAngle = v),
          _stepper('زاوية العشاء', s.ishaAngle, 14, 19, (v) => s.ishaAngle = v),
          SizedBox(
            height: 54,
            child: Row(children: [
              Expanded(child: Text('العشاء بعد المغرب بـ', style: SK.t(14.5))),
              IconButton(onPressed: () => setState(() {
                    s.ishaInterval = (s.ishaInterval - 15).clamp(0, 150);
                    _apply();
                  }), icon: const Ico('minus', size: 16)),
              SizedBox(width: 64, child: Text(s.ishaInterval == 0 ? 'بالزاوية' : '${s.ishaInterval} د', textAlign: TextAlign.center, style: SK.t(14))),
              IconButton(onPressed: () => setState(() {
                    s.ishaInterval = (s.ishaInterval + 15).clamp(0, 150);
                    _apply();
                  }), icon: Ico('plus', size: 16, color: SK.lilac)),
            ]),
          ),
          if (s.method == 'umm_al_qura')
            _switch('عشاء رمضان بعد المغرب بساعتين', 'أم القرى', s.ramadanIsha, (v) => setState(() {
                  s.ramadanIsha = v;
                  _apply();
                })),
        ]),
        _label('التاريخ الهجري: ${hijriLabel(DateTime.now(), adjust: s.hijriAdjust)}'),
        _seg(['-2', '-1', '0', '+1', '+2'], s.hijriAdjust + 2, (i) => setState(() {
              s.hijriAdjust = i - 2;
              _apply();
            })),
        const SizedBox(height: 16),
        GlassButton('رجّع الإعدادات الافتراضية للصلاة', onTap: () => setState(() {
              s.resetCalculation();
              _apply();
            })),
      ]),
    );
  }
}

class LocationSettings extends StatefulWidget {
  const LocationSettings({super.key});
  @override
  State<LocationSettings> createState() => _LocationSettingsState();
}

class _LocationSettingsState extends State<LocationSettings> {
  String? msg;
  final lat = TextEditingController(), lng = TextEditingController();

  @override
  void initState() {
    super.initState();
    lat.text = Settings.I.lat.toStringAsFixed(4);
    lng.text = Settings.I.lng.toStringAsFixed(4);
  }

  @override
  Widget build(BuildContext context) {
    final s = Settings.I;
    InputDecoration dec(String l) => InputDecoration(labelText: l, labelStyle: SK.t(12, c: SK.text3), border: InputBorder.none);
    return FeaturePage(
      title: 'الموقع',
      image: 'assets/bg/fajr.jpg',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Glass(radius: 22, padding: const EdgeInsets.all(16), child: Row(children: [Ico('pin', size: 20, color: SK.lilac), const SizedBox(width: 10), Expanded(child: Text(s.city, style: SK.t(17))), Text('${s.lat.toStringAsFixed(3)}, ${s.lng.toStringAsFixed(3)}', style: SK.t(11.5, c: SK.text3))])),
        if (msg != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(msg!, style: SK.t(13, c: SK.candle))),
        const SizedBox(height: 12),
        PearlButton('حدّد موقعي تاني', onTap: () async {
          final e = await Loc.detect();
          await Notify.rescheduleAll();
          final rough = e == null && await Loc.approximateOnly();
          setState(() => msg = e ?? (rough ? 'تم بالموقع التقريبي، وده كفاية للمواقيت. لو عايز دقة أعلى (للقبلة مثلًا): إعدادات الموبايل ← التطبيقات ← سكينة ← الأذونات ← الموقع ← شغّل «استخدام الموقع الدقيق»' : 'تم تحديث الموقع'));
        }),
        const SizedBox(height: 8),
        GlassButton('دوّر على مكانك', onTap: () async {
          final c = await pickCity(context);
          if (c != null) {
            await Loc.setCity(c);
            await Notify.rescheduleAll();
            setState(() {
              lat.text = c.lat.toStringAsFixed(4);
              lng.text = c.lng.toStringAsFixed(4);
            });
          }
        }),
        _label('إحداثيات يدوي'),
        Glass(
          radius: 18,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(children: [
            Expanded(child: TextField(controller: lat, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), style: SK.t(15), decoration: dec('خط العرض'))),
            const SizedBox(width: 12),
            Expanded(child: TextField(controller: lng, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), style: SK.t(15), decoration: dec('خط الطول'))),
          ]),
        ),
        const SizedBox(height: 8),
        GlassButton('حفظ الإحداثيات', onTap: () async {
          final a = parseNum(lat.text), b = parseNum(lng.text);
          if (a == null || b == null || a.abs() > 90 || b.abs() > 180) {
            setState(() => msg = 'الإحداثيات مش صحيحة');
            return;
          }
          s.lat = a;
          s.lng = b;
          s.city = 'إحداثيات يدوي';
          s.manualLocation = true;
          await _apply();
          setState(() => msg = 'تم الحفظ');
        }),
      ]),
    );
  }
}


/// «جرّب الإشعارات»: fire any of Sakina's notifications now, to see and hear exactly how it comes
/// (on the phone and on the watch).
class NotifyPreviewScreen extends StatelessWidget {
  const NotifyPreviewScreen({super.key});

  static const groups = [
    ('الأذان والصلاة', [
      ('adhan', 'الأذان', 'إشعار عائم بصوت الأذان · اسحبه يقف', 'sound'),
      ('tone', 'تنبيه الصلاة', 'للصلوات اللي على «تنبيه» بدل الأذان', 'bell'),
      ('pre', 'قبل الأذان', 'تذكير هادي قبل الصلاة', 'alarm'),
      ('iqama', 'الإقامة', 'بعد الأذان بالمدة اللي اخترتها', 'mihrab'),
    ]),
    ('الأذكار والقرآن', [
      ('morning', 'أذكار الصباح', 'النص كامل + زرار «قريت ✓»', 'sun'),
      ('evening', 'أذكار المساء', 'النص كامل + زرار «قريت ✓»', 'moon'),
      ('kahf', 'سورة الكهف', 'الجمعة، قبل الصلاة', 'quran'),
      ('wird', 'وِرد الختمة', 'لو لسه مخلّصتش ورد النهارده', 'book'),
      ('occasion', 'مناسبة', 'مثال: بكرة يوم عرفة', 'star'),
    ]),
    ('على الساعة', [
      ('watch:adhan', 'الأذان على الساعة', 'شاشة الأذان ونبضة التكبير', 'sound'),
      ('watch:pre', 'قبل الأذان على الساعة', 'عدّاد لحد الأذان ونقرتين خفاف', 'alarm'),
      ('watch:iqama', 'الإقامة على الساعة', '«صلّيت» و3 نقرات', 'mihrab'),
      ('watch:morning', 'الأذكار على الساعة', 'أول الذكر و«اقرأ»', 'sun'),
    ]),
    ('الصوت', [
      ('chime', 'بسملة فتح سكينة', 'المنشاوي · مش بتشتغل والموبايل صامت', 'sound'),
    ]),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(backgroundColor: SK.bg, title: Text('جرّب الإشعارات', style: SK.t(18))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
          child: Text('اضغط على أي واحد وهيوصلك دلوقتي بالظبط زي ما هيجيلك في وقته: شكله، وصوته، وأزراره. ولو الساعة متوصلة، هتشوفه عليها كمان.', style: SK.t(13, c: SK.text2, h: 1.7)),
        ),
        for (final (title, rows) in groups) ...[
          _label(title),
          _group([
            for (final (id, name, sub, icon) in rows)
              InkWell(
                onTap: () async {
                  HapticFeedback.selectionClick();
                  var note = 'اتبعت: $name';
                  if (id.startsWith('watch:')) {
                    final seen = await Wear.test(id.substring(6));
                    if (!seen) note = 'اتبعت للساعة. لو ماظهرش، اتأكد إن سكينة متسطّبة على الساعة وإنها متوصلة';
                  } else {
                    await Notify.preview(id);
                  }
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: SK.plum, duration: const Duration(seconds: 3), content: Text(note, style: SK.t(13))));
                },
                child: SizedBox(
                  height: 62,
                  child: Row(children: [
                    LilacGlass(radius: 12, padding: const EdgeInsets.all(8), child: Ico(icon, size: 17, color: SK.lilacSoft)),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [Text(name, style: SK.t(15)), Text(sub, style: SK.t(11.5, c: SK.text3))])),
                    const Ico('play', size: 18, color: SK.candle),
                  ]),
                ),
              ),
          ]),
        ],
      ]),
    );
  }
}

/// «التخصيص»: looks and extras that are a matter of taste. Everything starts off; nothing here
/// changes how Sakina works unless the owner turns it on.
class CustomizeSettings extends StatefulWidget {
  const CustomizeSettings({super.key});
  @override
  State<CustomizeSettings> createState() => _CustomizeSettingsState();
}

class _CustomizeSettingsState extends State<CustomizeSettings> {
  void _set(VoidCallback f) {
    setState(f);
    Settings.I.save();
    Wear.sync(); // the watch shows the same sky
  }

  /// «سمايا»: the owner's own sky, one painting of the 20 for each main page.
  Widget _mineRow(Settings s) {
    final on = s.skyScene == 5;
    const pages = ['اليوم', 'القرآن', 'الأذكار', 'القبلة', 'المزيد'];
    void use() {
      _set(() => s.skyScene = 5);
      Sky.scene.value = SkyScene.current();
    }

    Future<void> pick(int slot) async {
      HapticFeedback.selectionClick();
      final v = await showModalBottomSheet<int>(
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (ctx) => Sheet(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('لوحة «${pages[slot]}»', style: SK.t(18)),
            const SizedBox(height: 12),
            SizedBox(
              height: MediaQuery.sizeOf(ctx).height * 0.6,
              child: GridView.count(
                crossAxisCount: 4,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 2 / 3,
                children: [
                  for (var i = 1; i <= 20; i++)
                    GestureDetector(
                      onTap: () => Navigator.pop(ctx, i),
                      child: Container(
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: s.myPaintings[slot] == i ? SK.candle : Colors.transparent, width: 2)),
                        child: ClipRRect(borderRadius: BorderRadius.circular(10), child: SkyThumb(i)),
                      ),
                    ),
                ],
              ),
            ),
          ]),
        ),
      );
      if (v == null) return;
      s.myPaintings = [...s.myPaintings]..[slot] = v;
      use();
    }

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        use();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: on ? SK.candle : Colors.white.withValues(alpha: 0.12), width: on ? 2 : 1), color: Colors.white.withValues(alpha: 0.03)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Text('سمايا', style: SK.t(14, c: on ? SK.candle : SK.pearl)),
            const Spacer(),
            Text('دوس على أي لوحة وبدّلها', style: SK.t(11.5, c: SK.text3)),
          ]),
          const SizedBox(height: 8),
          SizedBox(
            height: 110,
            child: Row(children: [
              for (var k = 0; k < 5; k++) ...[
                Expanded(
                  child: GestureDetector(
                    onTap: () => pick(k),
                    child: Column(children: [
                      Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(10), child: SkyThumb(s.myPaintings[k]))),
                      const SizedBox(height: 4),
                      Text(pages[k], style: SK.t(10.5, c: SK.text3)),
                    ]),
                  ),
                ),
                if (k < 4) const SizedBox(width: 5),
              ],
            ]),
          ),
        ]),
      ),
    );
  }

  /// The mushaf's ornament colour (surah frames, ayah markers): with the sky, or a fixed one.
  Widget _mushafTintRow() {
    final s = Settings.I;
    const names = ['مع السما', 'ذهبي', 'أخضر', 'فضي'];
    final colors = [skyAccent(), SK.candle, const Color(0xFF6FBF8E), const Color(0xFFCFD4DC)];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('لون زخارف المصحف', style: SK.t(15)),
        Text('إطار اسم السورة وعلامات الآيات', style: SK.t(11.5, c: SK.text3)),
        const SizedBox(height: 10),
        Row(children: [
          for (var i = 0; i < 4; i++) ...[
            Expanded(
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  _set(() => s.mushafTint = i);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    color: s.mushafTint == i ? kGlassOn : Colors.white.withValues(alpha: 0.04),
                    border: Border.all(color: s.mushafTint == i ? kGlassOnEdge : Colors.white.withValues(alpha: 0.1)),
                  ),
                  child: Column(children: [
                    Container(width: 16, height: 16, decoration: BoxDecoration(shape: BoxShape.circle, color: colors[i])),
                    const SizedBox(height: 5),
                    Text(names[i], style: SK.t(12)),
                  ]),
                ),
              ),
            ),
            if (i < 3) const SizedBox(width: 6),
          ],
        ]),
      ]),
    );
  }

  /// One family: its five paintings side by side; [f] 0 is «تلقائي» (the family of this hour).
  Widget _familyRow(int f, Settings s) {
    final on = s.skyScene == f;
    final fam = f == 0 ? SkyScene.familyForNow(DateTime.now()) : f - 1;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        _set(() => s.skyScene = f);
        Sky.scene.value = SkyScene.current();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: on ? SK.candle : Colors.white.withValues(alpha: 0.12), width: on ? 2 : 1), color: Colors.white.withValues(alpha: 0.03)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Text(f == 0 ? 'تلقائي حسب الوقت' : SkyScene.families[f - 1].$1, style: SK.t(14, c: on ? SK.candle : SK.pearl)),
            const Spacer(),
            if (f == 0) Text('دلوقتي: ${SkyScene.families[fam].$1}', style: SK.t(11.5, c: SK.text3)),
          ]),
          const SizedBox(height: 8),
          SizedBox(
            height: 92,
            child: Row(children: [
              for (final i in SkyScene.families[fam].$2) ...[
                Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(10), child: SkyThumb(i))),
                if (i != SkyScene.families[fam].$2.last) const SizedBox(width: 5),
              ],
            ]),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = Settings.I;
    return FeaturePage(
      title: 'التخصيص',
      image: 'assets/bg/fajr.jpg',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _label('السما'),
        Text('كل سما 5 لوحات، واحدة لكل صفحة رئيسية، فمفيش لوحة بتتكرر وانت بتتنقل', style: SK.t(11.5, c: SK.text3)),
        const SizedBox(height: 8),
        for (var f = 0; f <= SkyScene.families.length; f++) ...[
          _familyRow(f, s),
          const SizedBox(height: 8),
        ],
        _mineRow(s),
        const SizedBox(height: 8),
        Text('أو دوس على العصاية اللي فوق في «اليوم» عشان تقلّب بينهم', style: SK.t(11.5, c: SK.text3)),
        _label('تعتيم الخلفية'),
        _group([
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text('طبقة غامقة ناعمة فوق اللوحة وتحت الكروت', style: SK.t(14))),
                Text(s.dim == 0 ? 'مقفولة' : '${(s.dim * 100 / 0.6).round()}٪', style: SK.t(13, c: SK.text3)),
              ]),
              Slider(
                value: s.dim,
                max: 0.6,
                divisions: 12,
                activeColor: SK.lilac,
                onChanged: (v) {
                  setState(() => s.dim = v);
                  Sky.style.value++;
                },
                onChangeEnd: (_) => s.save(),
              ),
              Text('لو الكلام مش واضح على لوحة معينة، علّي التعتيم شوية', style: SK.t(11.5, c: SK.text3)),
            ]),
          ),
        ]),
        _label('الحركة'),
        _group([
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _seg(['تلقائي', 'سلسة', 'مقفولة'], s.skyMotion < 0 ? 0 : (s.skyMotion == 2 ? 2 : 1), (i) {
                _set(() => s.skyMotion = const [-1, 0, 2][i]);
                uiTick.value++;
              }),
              const SizedBox(height: 8),
              Text(
                switch (s.skyMotion) {
                  0 || 1 => 'انتقالات ناعمة بين الصفحات والكروت',
                  2 => 'من غير أي حركة: الصفحات بتفتح على طول. الأخف للموبايلات القديمة',
                  _ => s.slowPhone ? 'سكينة لاحظت إن موبايلك محتاج يخف، فقفلت الحركة لوحدها' : 'ناعمة، وبتتقفل لوحدها لو الموبايل محتاج',
                },
                style: SK.t(11.5, c: SK.text3),
              ),
            ]),
          ),
        ]),
        _label('القرآن'),
        _group([
          _mushafTintRow(),
          const _MushafDownload(),
          _switch('المصحف على صفحة فاتحة', 'ورق وحبر بدل الليلي (وتقدر تبدّل من جوه المصحف كمان)', s.mushafLight, (v) => _set(() => s.mushafLight = v)),
          _switch('التلاوة متصلة', 'السورة كلها بصوت واحد متصل، بدل آية آية', s.wholeSurah, (v) => _set(() => s.wholeSurah = v)),
          _switch('وضع الحفظ', 'الآية بتظهر أول حرف من كل كلمة، ودوس عليها تظهر كاملة. ومعاها «كرر الآية» في المشغّل', s.hifz, (v) => _set(() => s.hifz = v)),
        ]),
        _label('الأذان'),
        _group([
          _switch('التنبيه القصير بالكلام', '«حان الآن موعد أذان العصر» بدل التكبيرتين، بصوت الموبايل العربي', s.shortSpoken, (v) {
            _set(() => s.shortSpoken = v);
            Notify.rescheduleAll();
          }),
          _switch('تحدّي الفجر', 'أذان الفجر ما يقفش غير لما تحل مسألة جمع صغيرة، عشان تصحى فعلًا', s.fajrChallenge, (v) {
            _set(() => s.fajrChallenge = v);
            Notify.rescheduleAll();
          }),
        ]),
        _label('أذكاري'),
        _MyAdhkar(onChanged: () => setState(() {})),
        const SizedBox(height: 8),
        _group([
          _switch('أذكاري بعد أذكار الصباح والمساء', 'تتقري في آخرهم', s.myAdhkarInDaily, (v) => _set(() => s.myAdhkarInDaily = v)),
        ]),
        if (!kPlayStore) ...[
        _label('أذكار على جنب الشاشة'),
        _group([
          _switch('ذكر صغير على جنب الشاشة', 'بيظهر فوق أي أبلكيشن ويختفي لوحده، أو دوس عليه', s.sideOn, (v) async {
            if (v && !await Side.canDraw()) {
              await Side.ask();
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: SK.plum, content: Text('اسمح لسكينة «بالظهور فوق التطبيقات» وارجع', style: SK.t(13))));
            }
            _set(() => s.sideOn = v);
            Side.sync();
          }),
          if (s.sideOn) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('كل قد إيه', style: SK.t(12, c: SK.text3)),
                const SizedBox(height: 6),
                _seg(['30 ث', 'دقيقة', '5 د', '15 د', '30 د'], [30, 60, 300, 900, 1800].indexOf(s.sideEvery), (i) {
                  _set(() => s.sideEvery = [30, 60, 300, 900, 1800][i]);
                  Side.sync();
                }),
                const SizedBox(height: 10),
                Text('من الساعة', style: SK.t(12, c: SK.text3)),
                const SizedBox(height: 6),
                _seg(['6ص', '8ص', '10ص', '12ظ'], [6, 8, 10, 12].indexOf(s.sideFrom ~/ 60), (i) {
                  _set(() => s.sideFrom = [6, 8, 10, 12][i] * 60);
                  Side.sync();
                }),
                const SizedBox(height: 10),
                Text('لحد الساعة', style: SK.t(12, c: SK.text3)),
                const SizedBox(height: 6),
                _seg(['8م', '10م', '12ل', '2ل'], [20, 22, 24, 26].indexOf(s.sideTo ~/ 60 + (s.sideTo < s.sideFrom ? 24 : 0)), (i) {
                  _set(() => s.sideTo = ([20, 22, 24, 26][i] * 60) % 1440);
                  Side.sync();
                }),
              ]),
            ),
            _switch('ورد الصلاة على النبي ﷺ', 'متقسّم على اليوم بين الأذكار', s.sideSalawat, (v) {
              _set(() => s.sideSalawat = v);
              Side.sync();
            }),
            _switch('أذكار الصباح والمساء ذكر ذكر', 'في وقتها، لحد ما تخلّصها', s.sideDaily, (v) {
              _set(() => s.sideDaily = v);
              Side.sync();
            }),
          ],
        ]),
        if (s.sideOn) Padding(padding: const EdgeInsets.only(top: 8), child: GlassButton('جرّب ذكر دلوقتي', onTap: Side.preview)),
        ],
        _label('الأذكار'),
        _group([
          _switch('أذكار الصباح على صفحة فاتحة', 'زي الورق، مريحة في نور النهار', s.adhkarDayLight, (v) => _set(() => s.adhkarDayLight = v)),
          _switch('أذكار المساء على صفحة غامقة', 'أغمق من العادي، مريحة للعين بالليل', s.adhkarNightDark, (v) => _set(() => s.adhkarNightDark = v)),
          // the same «Aa» sheet as inside the adhkar
          InkWell(
            onTap: () => showModalBottomSheet(
              context: context,
              backgroundColor: Colors.transparent,
              isScrollControlled: true,
              builder: (_) => DhikrStyleSheet(onChanged: () => setState(() {})),
            ),
            child: SizedBox(
              height: 62,
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text('شكل خط الأذكار', style: SK.t(15)),
                    Text('الحجم ${s.dhikrSize.round()} · ${s.dhikrBold ? 'عريض' : 'عادي'}${s.showVirtue ? ' · بالفضل' : ''}', style: SK.t(11.5, c: SK.text3)),
                  ]),
                ),
                Text('Aa', style: SK.t(16, w: FontWeight.w600, c: SK.text2)),
              ]),
            ),
          ),
        ]),
      ]),
    );
  }
}


/// «أذكاري»: your own adhkar — add, remove, drag to reorder. They're personal (no hadith source).
class _MyAdhkar extends StatefulWidget {
  const _MyAdhkar({required this.onChanged});
  final VoidCallback onChanged;
  @override
  State<_MyAdhkar> createState() => _MyAdhkarState();
}

class _MyAdhkarState extends State<_MyAdhkar> {
  void _save() {
    Settings.I.save();
    Side.sync();
    setState(() {});
    widget.onChanged();
  }

  Future<void> _add() async {
    final text = TextEditingController();
    var count = 1;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: Sheet(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('ذكر جديد', style: SK.t(18, w: FontWeight.w300)),
              const SizedBox(height: 10),
              Glass(
                radius: 18,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: TextField(controller: text, autofocus: true, maxLines: 4, minLines: 2, style: SK.t(16), decoration: InputDecoration(border: InputBorder.none, hintText: 'اكتب الذكر', hintStyle: SK.t(14, c: SK.text3))),
              ),
              const SizedBox(height: 10),
              Text('كام مرة؟', style: SK.t(12, c: SK.text3)),
              const SizedBox(height: 6),
              _seg(['1', '3', '7', '10', '33', '100'], [1, 3, 7, 10, 33, 100].indexOf(count), (i) => set(() => count = [1, 3, 7, 10, 33, 100][i])),
              const SizedBox(height: 14),
              PearlButton('ضيف', onTap: () => Navigator.pop(ctx, true)),
            ]),
          ),
        ),
      ),
    );
    if (ok == true && text.text.trim().isNotEmpty) {
      Settings.I.myAdhkar.add({'t': text.text.trim(), 'n': count});
      _save();
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = Settings.I.myAdhkar;
    return Glass(
      radius: 22,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Column(children: [
        if (list.isEmpty) Padding(padding: const EdgeInsets.all(12), child: Text('لسه مضفتش أذكار خاصة بيك', style: SK.t(13, c: SK.text3))),
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: true,
          onReorder: (a, b) {
            if (b > a) b--;
            list.insert(b, list.removeAt(a));
            _save();
          },
          children: [
            for (var i = 0; i < list.length; i++)
              ListTile(
                key: ValueKey('my$i${list[i]['t']}'),
                contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                title: Text(list[i]['t'] as String, maxLines: 2, overflow: TextOverflow.ellipsis, style: SK.t(14)),
                subtitle: Text('× ${list[i]['n']}', style: SK.t(11.5, c: SK.text3)),
                trailing: IconButton(
                  onPressed: () {
                    list.removeAt(i);
                    _save();
                  },
                  icon: const Ico('trash', size: 18, color: SK.text3),
                ),
              ),
          ],
        ),
        TextButton(onPressed: _add, child: Text('+ ضيف ذكر', style: SK.t(14, c: SK.candle))),
      ]),
    );
  }
}
