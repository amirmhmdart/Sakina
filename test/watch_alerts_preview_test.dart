import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sakina/data/adhkar.dart';
import 'package:sakina/theme.dart';
import 'package:sakina/widgets/ico.dart';

/// Design preview: what reaches the wrist through the day (Galaxy Watch6, 230 dp round).
/// Each kind of alert has its own screen, its own sky and its own pulse, so it can be told apart
/// without looking. The real screens are Compose (android/wear) and get built to match this.
const _sky = 'android/wear/src/main/res/drawable-nodpi/sky_';
const _d = 230.0;

Widget _round(String label, Widget child, {String sky = 'isha', double dim = 0.3}) => Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: _d + 14,
        height: _d + 14,
        padding: const EdgeInsets.all(7),
        decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF26262C)),
        child: ClipOval(
          child: Stack(fit: StackFit.expand, children: [
            const ColoredBox(color: SK.bg),
            Image.memory(File('$_sky$sky.jpg').readAsBytesSync(), fit: BoxFit.cover),
            ColoredBox(color: SK.bg.withValues(alpha: dim)),
            child,
          ]),
        ),
      ),
      const SizedBox(height: 8),
      SizedBox(width: _d + 24, child: Text(label, textAlign: TextAlign.center, style: SK.t(13, c: SK.text2, h: 1.4))),
    ]);

Widget _pill(String t, {bool on = false, double w = 128}) => Container(
      width: w,
      height: 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: on ? SK.candle : null,
        gradient: on ? null : LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white.withValues(alpha: 0.14), Colors.white.withValues(alpha: 0.06)]),
        borderRadius: BorderRadius.circular(19),
        border: on ? null : Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Text(t, style: SK.t(15.5, w: FontWeight.w600, c: on ? SK.ink : SK.pearl)),
    );

Widget _icon(String ic, {double s = 30}) => Container(
      width: s,
      height: s,
      decoration: BoxDecoration(shape: BoxShape.circle, color: SK.candle, boxShadow: [BoxShadow(color: SK.candle.withValues(alpha: 0.45), blurRadius: 12)]),
      child: Center(child: Ico(ic, size: s * 0.52, color: SK.ink)),
    );

/// The adhan: soft rings breathe out from the centre in time with the pulse.
Widget _adhan(String top, String name, String at, {String? line}) => Stack(alignment: Alignment.center, children: [
      for (final r in [200.0, 150.0])
        Container(width: r, height: r, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: SK.candle.withValues(alpha: r == 200 ? 0.10 : 0.18)))),
      Column(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(height: 6),
        Text(top, style: SK.t(14, c: SK.candle)),
        Text(name, style: SK.t(30, w: FontWeight.w300, h: 1.25)),
        Text(line ?? at, style: SK.t(line == null ? 14 : 15, c: SK.text2, h: 1.3)),
        const SizedBox(height: 10),
        _pill('صلّيت', on: true),
        const SizedBox(height: 6),
        _pill('إيقاف'),
      ]),
    ]);

/// Before the adhan: a short ring counting down, no buttons to chase.
Widget _pre() => Stack(alignment: Alignment.center, children: [
      SizedBox(
        width: 196,
        height: 196,
        child: CircularProgressIndicator(value: 0.68, strokeWidth: 3, color: SK.candle, backgroundColor: Colors.white.withValues(alpha: 0.10), strokeCap: StrokeCap.round),
      ),
      Column(mainAxisSize: MainAxisSize.min, children: [
        Text('المغرب', style: SK.t(18, c: SK.candle)),
        Text('10', style: SK.t(58, w: FontWeight.w200, h: 1.05)),
        Text('دقايق على الأذان', style: SK.t(15, c: SK.text2)),
        const SizedBox(height: 4),
        Text('4:58 م', style: SK.t(14, c: SK.text3)),
      ]),
    ]);

/// The iqama: a mihrab and three quick taps.
Widget _iqama() => Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      _icon('mihrab', s: 34),
      const SizedBox(height: 8),
      Text('إقامة صلاة', style: SK.t(15, c: SK.candle)),
      Text('المغرب', style: SK.t(30, w: FontWeight.w300, h: 1.2)),
      const SizedBox(height: 10),
      _pill('صلّيت', on: true),
    ]);

/// A reminder of the day: the icon, a title, the first words of what's waiting, one button.
Widget _ping(String ic, String title, String body, {String? source, String button = 'اقرأ', bool uthman = false}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 26),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        _icon(ic),
        const SizedBox(height: 6),
        Text(title, style: SK.t(19, w: FontWeight.w600, h: 1.25)),
        const SizedBox(height: 3),
        Text(body,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: uthman ? const TextStyle(fontFamily: SK.dhikr, fontSize: 16.5, height: 1.55, color: SK.pearl) : SK.t(14.5, c: SK.text2, h: 1.45)),
        if (source != null) Text(source, style: SK.t(11.5, c: SK.text3)),
        const SizedBox(height: 8),
        _pill(button, on: true, w: 118),
      ]),
    );

/// The pulses, drawn as bars on a time line (each bar = one buzz, height = strength).
Widget _pulses() {
  Widget line(String ic, String name, String note, List<(double, double, double)> bars) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(children: [
          _icon(ic, s: 28),
          const SizedBox(width: 12),
          SizedBox(
            width: 210,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: SK.t(16, w: FontWeight.w600)),
              Text(note, style: SK.t(12.5, c: SK.text3)),
            ]),
          ),
          Expanded(
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: SizedBox(
                height: 38,
                child: Stack(children: [
                  Positioned(left: 0, right: 0, bottom: 0, child: Container(height: 1, color: Colors.white12)),
                  for (final b in bars)
                    Positioned(
                      left: b.$1 * 0.16,
                      bottom: 0,
                      child: Container(width: (b.$2 * 0.16).clamp(4, 400), height: 38 * b.$3, decoration: BoxDecoration(color: SK.candle.withValues(alpha: 0.35 + 0.65 * b.$3), borderRadius: BorderRadius.circular(3))),
                    ),
                ]),
              ),
            ),
          ),
        ]),
      );
  // (start ms, length ms, strength 0–1)
  const takbir = [(0.0, 160.0, 0.8), (260.0, 160.0, 0.8), (520.0, 650.0, 1.0), (1500.0, 160.0, 0.8), (1760.0, 160.0, 0.8), (2020.0, 650.0, 1.0), (3100.0, 160.0, 0.8), (3360.0, 160.0, 0.8), (3620.0, 650.0, 1.0)];
  return Container(
    padding: const EdgeInsets.fromLTRB(22, 14, 22, 14),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(26),
      border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white.withValues(alpha: 0.08), Colors.white.withValues(alpha: 0.03)]),
    ),
    child: Column(children: [
      line('mihrab', 'الأذان · «نبضة التكبير»', 'على إيقاع «الله أكبر» ×3 · تتعرف من غير ما تبص', takbir),
      line('alarm', 'قبل الأذان', 'نقرتين خفاف', const [(0, 70, 0.45), (210, 70, 0.45)]),
      line('door', 'الإقامة', '3 نقرات سريعة', const [(0, 110, 0.7), (230, 110, 0.7), (460, 110, 0.7)]),
      line('sun', 'الأذكار والتذكيرات', 'لمسة واحدة هادية', const [(0, 280, 0.35)]),
    ]),
  );
}

/// The watch's own settings for its alerts (scrolls with the bezel).
Widget _settings(String title, List<(String, String, bool)> rows) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text(title, style: SK.t(15, c: SK.candle)),
        const SizedBox(height: 6),
        for (final r in rows)
          Container(
            margin: const EdgeInsets.symmetric(vertical: 2),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white.withValues(alpha: 0.12), Colors.white.withValues(alpha: 0.05)]),
            ),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r.$1, style: SK.t(15, w: FontWeight.w600, h: 1.25)),
                  if (r.$2.isNotEmpty) Text(r.$2, style: SK.t(12.5, c: SK.candle, h: 1.25)),
                ]),
              ),
              Container(
                width: 34,
                height: 20,
                padding: const EdgeInsets.all(2),
                alignment: r.$3 ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), color: r.$3 ? SK.candle : Colors.white24),
                child: Container(width: 16, height: 16, decoration: BoxDecoration(shape: BoxShape.circle, color: r.$3 ? SK.ink : Colors.white70)),
              ),
            ]),
          ),
      ]),
    );

Widget _section(String title, String note, Widget body) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(title, style: SK.t(22, c: SK.candle)),
      Text(note, style: SK.t(13, c: SK.text3)),
      const SizedBox(height: 14),
      body,
      const SizedBox(height: 30),
    ]);

void main() {
  testWidgets('watch alerts preview', (tester) async {
    tester.view.physicalSize = const Size(1720, 2000) * 2;
    tester.view.devicePixelRatio = 2;
    await tester.runAsync(() async {
      final l = FontLoader('Plex');
      for (final f in ['ExtraLight', 'Light', 'Regular', 'Medium', 'SemiBold']) {
        l.addFont(rootBundle.load('assets/fonts/IBMPlexSansArabic-$f.ttf'));
      }
      await l.load();
      final u = FontLoader('UthmanTN')..addFont(rootBundle.load('assets/fonts/UthmanTN1-Ver10.otf'));
      await u.load();
    });
    // real adhkar from the app, with their sources
    final m = morning[2], e = evening[2];
    Widget wrap(List<Widget> c) => Wrap(spacing: 18, runSpacing: 18, alignment: WrapAlignment.center, children: c);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: SK.theme(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFF0B0612),
          body: Padding(
            padding: const EdgeInsets.all(26),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('سكينة على الساعة · التنبيهات', style: SK.t(26, w: FontWeight.w300)),
              Text('كل تنبيه ليه شاشته وسماه ونبضته. الساعة بتحسبها لوحدها، فبتوصل حتى لو الموبايل بعيد. مقاس Galaxy Watch6 الحقيقي.', style: SK.t(13, c: SK.text3)),
              const SizedBox(height: 22),
              _section('١ · الأذان', 'الشاشة بتنوّر لوحدها وبتمشي بعد 15 ثانية (الإشعار بيفضل). الحلقات بتتنفّس مع النبضة.', wrap([
                _round('الفجر · من ألفاظ أذان الفجر (أبو داود)', _adhan('حان الآن موعد', 'أذان الفجر', '4:57 ص', line: 'الصلاة خيرٌ من النوم'), sky: 'fajr', dim: 0.35),
                _round('الظهر', _adhan('حان الآن موعد', 'أذان الظهر', '11:46 ص'), sky: 'dhuhr', dim: 0.4),
                _round('الجمعة · الجمعة ٩', _adhan('يوم الجمعة', 'أذان الجمعة', '11:46 ص', line: 'فاسعوا إلى ذكر الله'), sky: 'dhuhr', dim: 0.4),
                _round('العصر', _adhan('حان الآن موعد', 'أذان العصر', '2:37 م'), sky: 'asr', dim: 0.35),
                _round('المغرب', _adhan('حان الآن موعد', 'أذان المغرب', '4:58 م'), sky: 'maghrib', dim: 0.3),
                _round('العشاء', _adhan('حان الآن موعد', 'أذان العشاء', '6:19 م'), sky: 'isha', dim: 0.3),
              ])),
              _section('٢ · قبله وبعده', 'تنبيه هادي من غير ما الشاشة تنوّر بالعافية: النبضة بتقولك، والشاشة لما ترفع إيدك.', wrap([
                _round('قبل الأذان بـ10 دقايق', _pre(), sky: 'maghrib', dim: 0.5),
                _round('الإقامة (بعد الأذان بالمدة اللي اخترتها)', _iqama(), sky: 'maghrib', dim: 0.45),
              ])),
              _section('٣ · طول اليوم', 'الأذكار والتذكيرات من غير مود أذان: لمسة واحدة، وتقرا الذكر على الساعة بعدّاده.', wrap([
                _round('أذكار الصباح', _ping('sun', 'أذكار الصباح', m.text, source: m.source, uthman: true), sky: 'fajr', dim: 0.55),
                _round('أذكار المساء', _ping('moon', 'أذكار المساء', e.text, source: e.source, uthman: true), sky: 'asr', dim: 0.55),
                _round('الجمعة · الكهف', _ping('quran', 'سورة الكهف', 'الجمعة · اقرأ سورة الكهف قبل الصلاة', button: 'تمام'), sky: 'dhuhr', dim: 0.55),
                _round('الجمعة · آخر ساعة', _ping('hands', 'آخر ساعة من الجمعة', 'ساعة يُرجى فيها الإجابة، ادعُ بما تحب', button: 'تمام'), sky: 'asr', dim: 0.55),
                _round('وِرد الختمة', _ping('book', 'وِردك من الختمة', 'فاضل 5 صفحات النهارده', button: 'تمام'), sky: 'isha', dim: 0.55),
              ])),
              _section('٤ · تحسّها من غير ما تبص', 'كل نوع ليه نبضة مختلفة، فتعرف ده أذان ولا تذكير والإيد في جيبك.', _pulses()),
              _section('٥ · التخصيص على الساعة', 'صفحة «التنبيهات» في تطبيق الساعة (بتلف بالإطار). نفس الاختيارات موجودة في الموبايل تحت «الساعة».', wrap([
                _round('الأذان', _settings('الأذان على الساعة', [('النبضة', 'نبضة التكبير', true), ('صوت من الساعة', 'تكبيرة قصيرة', true), ('الشاشة تنوّر', 'تمشي بعد 15 ث', true)]), dim: 0.72),
                _round('لكل صلاة', _settings('الصلوات', [('الفجر', 'أذان + صوت', true), ('الظهر', 'أذان', true), ('العصر', 'أذان', true), ('المغرب', 'أذان', true)]), dim: 0.72),
                _round('باقي التنبيهات', _settings('على الساعة كمان', [('قبل الأذان', '', true), ('الإقامة', '', true), ('الأذكار', 'الصباح والمساء', true), ('الكهف والورد', '', false)]), dim: 0.72),
              ])),
            ]),
          ),
        ),
      ),
    ));
    await tester.runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/x_watch_alerts.png'));
  });
}
