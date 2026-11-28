import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/prayer.dart';
import '../data/settings.dart';
import '../services/audio.dart';
import '../services/location.dart';
import '../services/notify.dart';
import '../theme.dart';
import '../widgets/ico.dart';
import 'adhan_screen.dart';
import 'adhan_voices.dart';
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
                decoration: BoxDecoration(color: sel == i ? SK.pearl : Colors.transparent, borderRadius: BorderRadius.circular(10)),
                child: Text(labels[i], style: SK.t(12.5, w: sel == i ? FontWeight.w600 : FontWeight.w400, c: sel == i ? SK.ink : SK.pearl)),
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
  String open = 'fajr';

  @override
  Widget build(BuildContext context) {
    final s = Settings.I;
    return FeaturePage(
      title: 'الأذان والتنبيهات',
      image: 'assets/bg/isha.jpg',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
                            _switch('تنبيه الإقامة', 'بعد الأذان بـ ${a.iqamaAfter} دقيقة', a.iqama, (v) => setState(() {
                                  a.iqama = v;
                                  _apply();
                                })),
                            if (a.iqama)
                              _seg(['10 د', '15 د', '20 د', '25 د'], [10, 15, 20, 25].indexOf(a.iqamaAfter).clamp(0, 3), (i) => setState(() {
                                    a.iqamaAfter = [10, 15, 20, 25][i];
                                    _apply();
                                  })),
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
            subtitle: Text('٢٠ ثانية، بنفس الطريقة اللي هيجيلك بيها في وقته', style: SK.t(11.5, c: SK.text3)),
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
                      trailing: const Ico('fwd', size: 16, color: SK.lilac),
                      onTap: () async {
                        await AdhanNative.dndAccess();
                        setState(() {});
                      },
                    ),
            ),
        ]),
        _label('على الشاشة'),
        _group([
          _switch('عدّاد الصلاة القادمة في الإشعارات', 'إشعار ثابت هادي بيعد لحد الأذان', s.ongoingNext, (v) => setState(() {
                s.ongoingNext = v;
                _apply();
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
          _switch('أذكار الصباح', 'بعد الفجر بحوالي ٢٥ دقيقة · بتختفي لو قريتها', s.morningReminder, (v) => setState(() {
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
              _seg(['٢', '٣', '٤', '٦'], const [2, 3, 4, 6].indexOf(s.dailyCap).clamp(0, 3), (i) => setState(() {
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
              _seg(['٩ م', '١٠ م', '١١ م', '١٢ ص'], const [21, 22, 23, 24].indexOf(s.quietFrom ~/ 60).clamp(0, 3), (i) => setState(() {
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
          ListTile(contentPadding: EdgeInsets.zero, title: Text('تشغيل سكينة في الخلفية', style: SK.t(15)), subtitle: Text('من غير توفير بطارية · Samsung: Never sleeping apps', style: SK.t(11.5, c: SK.text3)), trailing: const Ico('battery', size: 20, color: SK.lilac), onTap: Notify.requestBattery),
          ListTile(contentPadding: EdgeInsets.zero, title: Text('التشغيل التلقائي', style: SK.t(15)), subtitle: Text('Xiaomi / Oppo / Huawei: اسمح لسكينة تشتغل لوحدها', style: SK.t(11.5, c: SK.text3)), trailing: const Ico('loop', size: 20, color: SK.lilac), onTap: NativeFiles.openAutostart),
          ListTile(contentPadding: EdgeInsets.zero, title: Text('منبّه في الثانية بالظبط', style: SK.t(15)), subtitle: Text('Alarms & reminders', style: SK.t(11.5, c: SK.text3)), trailing: const Ico('alarm', size: 20, color: SK.lilac), onTap: Notify.requestExactAlarms),
          ListTile(contentPadding: EdgeInsets.zero, title: Text('شاشة الأذان فوق القفل', style: SK.t(15)), trailing: const Ico('sound', size: 20, color: SK.lilac), onTap: Notify.requestFullScreen),
          ListTile(contentPadding: EdgeInsets.zero, title: Text('الإشعارات', style: SK.t(15)), trailing: const Ico('bell', size: 20, color: SK.lilac), onTap: Notify.requestNotifications),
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
              }), icon: const Ico('plus', size: 16, color: SK.lilac)),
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
        GlassButton('اختار الطريقة المعتمدة في بلدي تلقائي', onTap: () => setState(() {
              s.method = methodFor(s.lat, s.lng);
              _apply();
            })),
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
                    }), icon: const Ico('plus', size: 16, color: SK.lilac)),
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
                  }), icon: const Ico('plus', size: 16, color: SK.lilac)),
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
        Glass(radius: 22, padding: const EdgeInsets.all(16), child: Row(children: [const Ico('pin', size: 20, color: SK.lilac), const SizedBox(width: 10), Expanded(child: Text(s.city, style: SK.t(17))), Text('${s.lat.toStringAsFixed(3)}, ${s.lng.toStringAsFixed(3)}', style: SK.t(11.5, c: SK.text3))])),
        if (msg != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(msg!, style: SK.t(13, c: SK.candle))),
        const SizedBox(height: 12),
        PearlButton('حدّد موقعي تاني', onTap: () async {
          final e = await Loc.detect();
          await Notify.rescheduleAll();
          setState(() => msg = e ?? 'تم تحديث الموقع');
        }),
        const SizedBox(height: 8),
        GlassButton('اختار مدينة', onTap: () async {
          final c = await pickCity(context);
          if (c != null) {
            await Loc.setCity(c);
            await Notify.rescheduleAll();
            setState(() {});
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
          final a = double.tryParse(lat.text), b = double.tryParse(lng.text);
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
                  await Notify.preview(id);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: SK.plum, duration: const Duration(seconds: 2), content: Text('اتبعت: $name', style: SK.t(13))));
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
