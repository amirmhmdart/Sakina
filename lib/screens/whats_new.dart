import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/quran.dart' show arabicDigits;
import '../data/settings.dart';
import '../services/updates.dart';
import '../theme.dart';
import 'about.dart' show appVersion;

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

/// After updating: what's new in this version, once.
Future<void> showWhatsNew(BuildContext context) => _sheet(
      context,
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('الجديد في سكينة ${_digits(appVersion)}', style: SK.t(22, w: FontWeight.w300)),
        const SizedBox(height: 14),
        for (final (h, b) in whatsNew) ...[
          Text(h, style: SK.t(15, c: SK.candle)),
          const SizedBox(height: 4),
          Text(b, style: SK.t(13.5, c: SK.text2, h: 1.7)),
          const SizedBox(height: 14),
        ],
        const SizedBox(height: 4),
        PearlButton('تمام', onTap: () => Navigator.pop(context)),
      ]),
    );

/// A newer version is on GitHub: what's in it, and a button to get it.
Future<void> showUpdate(BuildContext context, Release r) => _sheet(
      context,
      Builder(builder: (ctx) {
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('فيه تحديث جديد', style: SK.t(12.5, c: SK.lilac)),
          const SizedBox(height: 2),
          Text('سكينة ${_digits(r.version)}', style: SK.t(24, w: FontWeight.w300)),
          Text('عندك دلوقتي ${_digits(appVersion)}', style: SK.t(12, c: SK.text3)),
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
Future<void> greetUpdates(BuildContext context) async {
  if (await Updates.firstRunOfVersion()) {
    if (context.mounted) await showWhatsNew(context);
    return;
  }
  if (kPlayStore || !Settings.I.updateCheck) return;
  final r = await Updates.check();
  if (r != null && context.mounted) await showUpdate(context, r);
}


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
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: SK.plum, content: Text('عندك أحدث نسخة (${_digits(appVersion)})', style: SK.t(13))));
  }
}
