import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:sakina/data/adhkar.dart';
import 'package:sakina/services/planner.dart';
import 'package:sakina/theme.dart';
import 'package:sakina/widgets/ico.dart';

/// A faithful sketch of how Android (Samsung One UI, dark) draws Sakina's notifications, and how a
/// Galaxy Watch mirrors them. The system draws them; Sakina sets the texts, the candle icon tint,
/// the full text (BigText) and the buttons, which are the real ones below.
const _cardBg = Color(0xFF232228);
const _shade = Color(0xFF0E0E11);
const _sub = Color(0xFFA9A7B0);

Widget _icon(String ic) => Container(width: 26, height: 26, decoration: const BoxDecoration(shape: BoxShape.circle, color: SK.candle), child: Center(child: Ico(ic, size: 14, color: SK.ink)));

Widget _chevron() => Container(width: 22, height: 22, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.08)), child: const Center(child: Ico('back', size: 11, color: _sub)));

Widget _note({required String ic, required String title, String? body, String? big, List<String> actions = const [], String when = 'الآن', Widget? trailing, bool expanded = false}) => Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(color: _cardBg, borderRadius: BorderRadius.circular(26)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          _icon(ic),
          const SizedBox(width: 10),
          Text('سكينة', style: SK.t(12.5, c: SK.candle)),
          Text('  ·  $when', style: SK.t(12, c: _sub)),
          const Spacer(),
          if (trailing != null) trailing,
          _chevron(),
        ]),
        const SizedBox(height: 8),
        Text(title, style: SK.t(15.5, w: FontWeight.w600)),
        if (body != null && big == null) Text(body, style: SK.t(14, c: _sub, h: 1.5)),
        if (big != null) ...[
          const SizedBox(height: 4),
          Text(big, maxLines: expanded ? 9 : 2, overflow: TextOverflow.ellipsis, style: SK.t(14, c: const Color(0xFFDAD8E0), h: 1.6)),
        ],
        if (actions.isNotEmpty) ...[
          const SizedBox(height: 10),
          Row(children: [for (final a in actions) Padding(padding: const EdgeInsetsDirectional.only(end: 26), child: Text(a, style: SK.t(14, w: FontWeight.w600, c: SK.candle)))]),
        ],
      ]),
    );

Widget _label(String t) => Padding(padding: const EdgeInsets.fromLTRB(4, 18, 4, 8), child: Text(t, style: SK.t(14, w: FontWeight.w600, c: SK.lilacSoft)));

class PhoneNotifMock extends StatelessWidget {
  const PhoneNotifMock({super.key});
  @override
  Widget build(BuildContext context) {
    final morning = adhkarDigest(chapters[0]);
    return Scaffold(
      backgroundColor: _shade,
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(14, 10, 14, 30), children: [
          Text('إشعارات سكينة على الموبايل', style: SK.t(22, w: FontWeight.w300)),
          Text('الشكل ده من Samsung (One UI، الوضع الليلي). الأيقونة بلون الشمعة، والنص كامل لما تفتح الإشعار.', style: SK.t(12.5, c: _sub, h: 1.6)),
          _label('١ · الأذان والموبايل في إيدك: إشعار عائم فوق أي تطبيق'),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
            child: Column(children: [
              _note(ic: 'sound', title: 'حان الآن موعد أذان العشاء', body: '6:17 م', actions: ['إيقاف', 'صلّيت'], trailing: const Padding(padding: EdgeInsets.only(left: 8), child: Ico('sound', size: 16, color: SK.candle))),
              for (final w in [0.62, 0.45]) Align(alignment: AlignmentDirectional.centerStart, child: FractionallySizedBox(widthFactor: w, child: Container(height: 28, margin: const EdgeInsets.only(bottom: 8), decoration: BoxDecoration(color: const Color(0xFFE6E6EC), borderRadius: BorderRadius.circular(14))))),
            ]),
          ),
          const SizedBox(height: 6),
          Text('اضغط عليه ← شاشة الأذان · اسحبه لبرّه ← الأذان يقف · والموبايل مقفول ← شاشة الأذان كاملة', style: SK.t(12, c: _sub, h: 1.5)),
          _label('٢ · في الستارة'),
          _note(ic: 'today', title: 'الصلاة القادمة: العشاء', body: 'الأذان 6:17 م', trailing: Padding(padding: const EdgeInsets.only(left: 8), child: Text('1:16:04', style: SK.t(13, c: SK.candle)))),
          _note(ic: 'sun', title: 'أذكار الصباح', big: morning, actions: ['قريت ✓'], expanded: true, when: '5:22 ص'),
          _note(ic: 'moon', title: 'أذكار المساء', big: adhkarDigest(chapters[1]), actions: ['قريت ✓'], when: '3:06 م'),
          _note(ic: 'alarm', title: 'المغرب بعد 10 دقيقة', body: 'الأذان 4:55 م', when: '4:45 م'),
          _note(ic: 'bell', title: 'إقامة صلاة المغرب', body: 'قوموا إلى الصلاة', actions: ['صلّيت'], when: '5:10 م'),
          _note(ic: 'quran', title: 'سورة الكهف', big: '«من قرأ سورة الكهف في يوم الجمعة أضاء له من النور ما بين الجمعتين»\nرواه الحاكم والبيهقي، وصحّحه الألباني', expanded: true, when: 'الجمعة 9:43 ص'),
          _note(ic: 'book', title: 'وِردك من الختمة', body: 'فاضل ٥ صفحات النهارده', when: '6:42 م'),
          _note(ic: 'star', title: 'بكرة يوم عرفة', big: '«صيام يوم عرفة أحتسب على الله أن يكفّر السنة التي قبله والسنة التي بعده»\nرواه مسلم', expanded: true, when: '5:15 م'),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------- the watch
const _sky = 'android/wear/src/main/res/drawable-nodpi/sky_';

Widget _watch(String label, Widget child, {bool sakina = false}) => Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 244,
        height: 244,
        padding: const EdgeInsets.all(7),
        decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF26262C)),
        child: ClipOval(
          child: Stack(fit: StackFit.expand, children: [
            const ColoredBox(color: Colors.black),
            if (sakina) Image.memory(File('${_sky}isha.jpg').readAsBytesSync(), fit: BoxFit.cover),
            if (sakina) ColoredBox(color: SK.bg.withValues(alpha: 0.3)),
            child,
          ]),
        ),
      ),
      const SizedBox(height: 8),
      SizedBox(width: 260, child: Text(label, textAlign: TextAlign.center, style: SK.t(13, c: SK.text2, h: 1.4))),
    ]);

Widget _wNote(String ic, String title, String text, {String? button}) => SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(), // the rest is a scroll away on the watch
      padding: const EdgeInsets.fromLTRB(26, 30, 26, 0),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [_icon(ic), const SizedBox(width: 6), Text('سكينة', style: SK.t(12.5, c: Colors.white70))]),
        const SizedBox(height: 4),
        Text(title, textAlign: TextAlign.center, style: SK.t(17, w: FontWeight.w600)),
        const SizedBox(height: 3),
        Text(text, textAlign: TextAlign.center, maxLines: button == null ? 4 : 2, overflow: TextOverflow.ellipsis, style: SK.t(14, c: Colors.white, h: 1.45)),
        if (button != null) ...[
          const SizedBox(height: 8),
          Container(width: 150, height: 38, alignment: Alignment.center, decoration: BoxDecoration(color: const Color(0xFF2E2E34), borderRadius: BorderRadius.circular(19)), child: Text(button, style: SK.t(15, w: FontWeight.w600))),
        ],
      ]),
    );

Widget _pill(String t, {bool on = false}) => Container(
      width: 130,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: on ? SK.candle : Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20), border: on ? null : Border.all(color: Colors.white.withValues(alpha: 0.16))),
      child: Text(t, style: SK.t(16, w: FontWeight.w600, c: on ? SK.ink : SK.pearl)),
    );

class WatchNotifMock extends StatelessWidget {
  const WatchNotifMock({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0612),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('تنبيهات سكينة على الساعة', style: SK.t(22, w: FontWeight.w300)),
          Text('الأذان بشاشة سكينة نفسها (من تطبيق الساعة). باقي التذكيرات بتيجي من الموبايل، وSamsung بترسمها بالأسود بنصها الكامل وأزرارها.', style: SK.t(12.5, c: SK.text3, h: 1.6)),
          const SizedBox(height: 18),
          Wrap(spacing: 22, runSpacing: 22, alignment: WrapAlignment.center, children: [
            _watch('الأذان: شاشة سكينة + اهتزاز مميز', Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text('حان الآن موعد', style: SK.t(14, c: SK.candle)),
              Text('أذان العشاء', style: SK.t(28, w: FontWeight.w300, h: 1.3)),
              Text('6:17 م', style: SK.t(14, c: SK.text2)),
              const SizedBox(height: 10),
              _pill('صلّيت', on: true),
              const SizedBox(height: 6),
              _pill('إيقاف'),
              const SizedBox(height: 20),
            ]), sakina: true),
            _watch('أذكار الصباح (اسحب لفوق تقرا الباقي)', _wNote('sun', 'أذكار الصباح', 'اللَّهُ لَا إِلَٰهَ إِلَّا هُوَ الْحَيُّ الْقَيُّومُ ۚ لَا تَأْخُذُهُ سِنَةٌ وَلَا نَوْمٌ', button: 'قريت ✓')),
            _watch('قبل الأذان', _wNote('alarm', 'المغرب بعد 10 دقيقة', 'الأذان 4:55 م')),
            _watch('الإقامة', _wNote('bell', 'إقامة صلاة المغرب', 'قوموا إلى الصلاة', button: 'صلّيت')),
            _watch('سورة الكهف', _wNote('quran', 'سورة الكهف', '«من قرأ سورة الكهف في يوم الجمعة أضاء له من النور ما بين الجمعتين»')),
            _watch('ورد الختمة', _wNote('book', 'وِردك من الختمة', 'فاضل ٥ صفحات النهارده')),
            _watch('مناسبة', _wNote('star', 'بكرة يوم عرفة', '«صيام يوم عرفة أحتسب على الله أن يكفّر السنة التي قبله والسنة التي بعده»')),
          ]),
        ]),
      ),
    );
  }
}
