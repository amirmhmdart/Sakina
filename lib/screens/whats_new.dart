import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/quran.dart' show arabicDigits;
import '../data/settings.dart';
import '../services/updates.dart';
import '../theme.dart';
import '../services/app_version.dart';
import 'adhan_voices.dart';
import 'profile.dart';
import 'quran_screens.dart' show pickReciter;
import 'settings_screen.dart';
import 'tajweed_guide.dart';
import 'tajweed_pdf.dart';
import 'tour.dart';
import 'about.dart';

String get _installedVersion => _digits(AppVersion.installed ?? 'غير متاح');

String _digits(String v) => v.split('.').map((p) => int.tryParse(p) == null ? p : arabicDigits(int.parse(p))).join('.');

Future<void> _sheet(BuildContext context, Widget child) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.82),
        child: Sheet(padding: const EdgeInsets.fromLTRB(20, 10, 20, 30), child: Flexible(child: SingleChildScrollView(child: child))),
      ),
    );

String _shortcutLabel(WhatsNewTarget target) => switch (target) {
  WhatsNewTarget.tour => 'ابدأ الجولة',
  WhatsNewTarget.watchInfo => 'اعرف مزايا الساعة',
  WhatsNewTarget.quranSettings => 'افتح إعدادات القرآن',
  WhatsNewTarget.today => 'افتح اليوم',
  WhatsNewTarget.prayerTracking => 'افتح متابعة الصلاة',
  WhatsNewTarget.settings => 'افتح الإعدادات',
  WhatsNewTarget.fajrWake => 'افتح إعدادات الفجر',
  WhatsNewTarget.adhanSound => 'الصوت والتحكم',
  WhatsNewTarget.diagnosis => 'افتح فحص الأذان',
  WhatsNewTarget.voices => 'اختار صوت الأذان',
  WhatsNewTarget.reciters => 'افتح قائمة القرّاء',
  WhatsNewTarget.adhkar => 'افتح الأذكار',
  WhatsNewTarget.tajweed => 'افتح دليل التجويد',
  WhatsNewTarget.tajweedPdf => 'افتح مصحف التجويد',
  WhatsNewTarget.quran => 'افتح القرآن',
  WhatsNewTarget.notifications => 'افتح الإشعارات',
  WhatsNewTarget.appearance => 'افتح المظهر',
};

Future<WhatsNewTarget?> showWhatsNew(BuildContext context, {bool requiredOnFirstOpen = true}) => showModalBottomSheet<WhatsNewTarget>(
  context: context,
  isScrollControlled: true,
  isDismissible: !requiredOnFirstOpen,
  enableDrag: !requiredOnFirstOpen,
  backgroundColor: Colors.transparent,
  builder: (sheetContext) => PopScope(
    canPop: !requiredOnFirstOpen,
    child: Sheet(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
      child: SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.72,
        child: Column(children: [
          Text('الجديد في سكينة $_installedVersion', style: SK.t(22, w: FontWeight.w300)),
          const SizedBox(height: 12),
          Flexible(
            child: SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final (title, body, target) in whatsNew) ...[
                  Glass(
                    radius: 18,
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: SK.t(15, c: SK.candle)),
                      const SizedBox(height: 4),
                      Text(body, style: SK.t(13, c: SK.text2, h: 1.6)),
                      TextButton(onPressed: () => Navigator.of(sheetContext).pop(target), child: Text(_shortcutLabel(target))),
                    ]),
                  ),
                  const SizedBox(height: 8),
                ],
                ExpansionTile(
                  title: Text('وفي ${_digits(whatsNewBeforeVersion)} اللي قبلها', style: SK.t(13, c: SK.lilac)),
                  children: [
                    for (final (title, body) in whatsNewBefore)
                      ListTile(title: Text(title, style: SK.t(14)), subtitle: Text(body, style: SK.t(12.5, c: SK.text3))),
                  ],
                ),
                ExpansionTile(
                  title: Text('سكينة ${_digits('1.1.1')}', style: SK.t(13, c: SK.lilac)),
                  children: [
                    for (final (title, body) in whatsNewOlder)
                      ListTile(title: Text(title, style: SK.t(14)), subtitle: Text(body, style: SK.t(12.5, c: SK.text3))),
                  ],
                ),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          PearlButton('تمام', onTap: () => Navigator.of(sheetContext).pop()),
        ]),
      ),
    ),
  ),
);

/// A newer version is on GitHub: what's in it, and a button to get it.
Future<void> showUpdate(BuildContext context, Release r) => _sheet(
      context,
      Builder(builder: (ctx) {
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('فيه تحديث جديد', style: SK.t(12.5, c: SK.lilac)),
          const SizedBox(height: 2),
          Text('سكينة ${_digits(r.version)}', style: SK.t(24, w: FontWeight.w300)),
          Text('عندك دلوقتي $_installedVersion', style: SK.t(12, c: SK.text3)),
          if (r.notes.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text('الجديد فيه', style: SK.t(15, c: SK.candle)),
            const SizedBox(height: 6),
            Text(r.notes, style: SK.t(13.5, c: SK.text2, h: 1.7)),
          ],
          const SizedBox(height: 18),
          // «حدّث دلوقتي»: downloads inside Sakina and opens the installer (no hunting for the GitHub link)
          _InstallButton(r),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: GlassButton('بعدين', onTap: () => Navigator.pop(ctx))),
            const SizedBox(width: 10),
            Expanded(
              child: GlassButton('تخطّى الإصدار ده', onTap: () {
                Updates.skip(r.version);
                Navigator.pop(ctx);
              }),
            ),
          ]),
        ]);
      }),
    );

/// On opening the home screen: what's new after an update, else a newer version if there is one.
Future<bool> greetUpdates(BuildContext context, ValueChanged<int> onGo) async {
  if (await Updates.firstRunOfVersion()) {
    if (!context.mounted) return false;
    final target = await showWhatsNew(context);
    if (!context.mounted) return false;
    await Updates.markSeen();
    if (!context.mounted) return true;
    await _openReleaseTarget(context, target, onGo);
    if (target == null) return false;
    return true;
  }
  if (kPlayStore || !Settings.I.updateCheck) return false;
  final r = await Updates.check();
  final play = await Updates.playMove();
  if (play != null && context.mounted) {
    await showPlayMove(context, play);
  } else if (r != null && context.mounted) {
    await showUpdate(context, r);
  }
  return false;
}

Future<void> openReleaseNotes(BuildContext context) async {
  final target = await showWhatsNew(context, requiredOnFirstOpen: false);
  if (context.mounted) await _openReleaseTarget(context, target, (_) {});
}

Future<void> _openReleaseTarget(BuildContext context, WhatsNewTarget? target, ValueChanged<int> onGo) async {
    switch (target) {
      case WhatsNewTarget.tour:
        await TourScreen.show(context);
      case WhatsNewTarget.watchInfo:
        openSettingsPage(context, const WatchOverview());
      case WhatsNewTarget.quranSettings:
        openSettingsPage(context, const CustomizeSettings(section: CustomizeSection.quran));
      case WhatsNewTarget.prayerTracking:
        openSettingsPage(context, const ProfileScreen());
      case WhatsNewTarget.today:
        onGo(0);
      case WhatsNewTarget.settings:
        openSettingsPage(context, const SettingsHome());
      case WhatsNewTarget.fajrWake:
        openSettingsPage(context, const AlertsSettings(section: AdhanSection.prayers, initialPrayer: Prayer.fajr));
      case WhatsNewTarget.adhanSound:
        openSettingsPage(context, const AlertsSettings(section: AdhanSection.sound));
      case WhatsNewTarget.diagnosis:
        openSettingsPage(context, const AlertsSettings(section: AdhanSection.diagnosis));
      case WhatsNewTarget.voices:
        openSettingsPage(context, const AdhanVoicesScreen());
      case WhatsNewTarget.reciters:
        await pickReciter(context);
      case WhatsNewTarget.adhkar:
        onGo(2);
      case WhatsNewTarget.tajweed:
        openSettingsPage(context, const TajweedGuide());
      case WhatsNewTarget.tajweedPdf:
        openSettingsPage(context, const TajweedPdfLibrary());
      case WhatsNewTarget.quran:
        onGo(1);
      case WhatsNewTarget.notifications:
        openSettingsPage(context, const NotificationsSettings());
      case WhatsNewTarget.appearance:
        openSettingsPage(context, const CustomizeSettings());
      case null:
        return;
    }
}

/// Sakina is on Google Play now: GitHub copies can't update into it (another signature), so the person
/// backs up, uninstalls once and installs from Play. Shown every 3 days until they move.
Future<void> showPlayMove(BuildContext context, String url) => _sheet(
      context,
      Builder(builder: (ctx) {
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('سكينة نزلت على Google Play', style: SK.t(12.5, c: SK.lilac)),
          const SizedBox(height: 2),
          Text('التحديثات من هنا ورايح من Play', style: SK.t(22, w: FontWeight.w300)),
          const SizedBox(height: 14),
          Text('النسخة اللي عندك من GitHub مش هتتحدّث من Play لوحدها، لازم تنقلها مرة واحدة:', style: SK.t(13.5, c: SK.text2, h: 1.7)),
          const SizedBox(height: 10),
          for (final (n, t) in const [
            ('1', 'من «البروفايل» سجّل دخول بجوجل ودوس «احفظ دلوقتي»، عشان وردك وختمتك وأذكارك ما يضيعوش.'),
            ('2', 'امسح سكينة من الموبايل (ومن الساعة لو عليها).'),
            ('3', 'نزّلها من Play، وسجّل دخول بنفس الحساب يرجعلك كل حاجة.'),
          ]) ...[
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(n, style: SK.t(15, c: SK.candle)),
              const SizedBox(width: 10),
              Expanded(child: Text(t, style: SK.t(13.5, c: SK.text2, h: 1.7))),
            ]),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 10),
          PearlButton('افتح Google Play', onTap: () {
            Navigator.pop(ctx);
            launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication).catchError((_) => false);
          }),
          const SizedBox(height: 10),
          GlassButton('بعدين', onTap: () => Navigator.pop(ctx)),
        ]);
      }),
    );


class _InstallButton extends StatefulWidget {
  const _InstallButton(this.r);
  final Release r;
  @override
  State<_InstallButton> createState() => _InstallButtonState();
}

class _InstallButtonState extends State<_InstallButton> {
  double? p;
  String? err;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (p != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(value: p, minHeight: 5, color: SK.candle, backgroundColor: Colors.white12)),
          ),
        if (err != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(err!, style: SK.t(12.5, c: SK.candle))),
        PearlButton(p == null ? 'حدّث دلوقتي' : 'بيتحمّل… ${(p! * 100).round()}٪', onTap: p != null
            ? null
            : () async {
                HapticFeedback.selectionClick();
                setState(() {
                  p = 0;
                  err = null;
                });
                final e = await Updates.install(widget.r, (v) {
                  if (mounted) setState(() => p = v);
                });
                if (!mounted) return;
                if (e != null && !widget.r.url.endsWith('.apk')) await launchUrl(Uri.parse(widget.r.url), mode: LaunchMode.externalApplication).catchError((_) => false);
                setState(() {
                  p = null;
                  err = e;
                });
              }),
      ]);
}

/// From the settings: check now (ignores the twice-a-day limit and the skipped version).
Future<void> checkUpdatesNow(BuildContext context) async {
  final r = await Updates.check(force: true);
  if (!context.mounted) return;
  if (r != null) {
    await showUpdate(context, r);
  } else {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: SK.plum, content: Text('عندك أحدث نسخة ($_installedVersion)', style: SK.t(13))));
  }
}
