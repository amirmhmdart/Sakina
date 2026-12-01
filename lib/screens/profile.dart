import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/settings.dart';
import '../theme.dart';
import '../widgets/ico.dart';
import '../widgets/living_bg.dart';
import 'adhan_voices.dart';
import '../data/quran.dart';
import '../services/account.dart';
import 'about.dart';
import 'auth.dart';
import 'features.dart';
import 'more.dart';
import 'settings_screen.dart';

/// Profile: who you are, your streak and your week, and the doors to your settings.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final sc = ScrollController();
  int khatmas = 0;

  @override
  void initState() {
    super.initState();
    Account.I.addListener(_refresh);
    KhatmaPlan.load().then((p) => mounted ? setState(() => khatmas = p?.completed ?? 0) : null);
  }

  void _refresh() => mounted ? setState(() {}) : null;

  @override
  void dispose() {
    Account.I.removeListener(_refresh);
    super.dispose();
  }

  String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 2) return 'دلوقتي';
    if (d.inHours < 1) return 'من ${d.inMinutes} ${minWord(d.inMinutes)}';
    if (d.inDays < 1) return 'من ${d.inHours} ساعة';
    return 'من ${d.inDays} يوم';
  }

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: SK.plum,
        title: Text('مسح الحساب؟', style: SK.t(19)),
        content: Text('هنمسح النسخة المحفوظة على حسابك وحساب سكينة نفسه، ومينفعش نرجّعهم. سجلّك اللي على الموبايل ده هيفضل زي ما هو.', style: SK.t(14, c: SK.text2, h: 1.6)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('لا', style: SK.t(14, c: SK.text2))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('امسح', style: SK.t(14, w: FontWeight.w600, c: const Color(0xFFFF8A8A)))),
        ],
      ),
    );
    if (ok == true) {
      final done = await Account.I.deleteAccount();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(backgroundColor: SK.plum, content: Text(done ? 'اتمسح الحساب' : (Account.I.error ?? ''), style: SK.t(13))));
    }
  }

  Widget _account() {
    final a = Account.I;
    final u = a.user;
    if (u == null) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [SK.lilac.withValues(alpha: 0.14), Colors.white.withValues(alpha: 0.03)]),
          border: Border.all(color: SK.lilac.withValues(alpha: 0.3)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Ico('cloud', size: 22, color: SK.lilacSoft),
            const SizedBox(width: 10),
            Expanded(child: Text('احفظ سجلّك على حسابك', style: SK.t(17))),
          ]),
          const SizedBox(height: 6),
          Text('صلواتك، والسلسلة، والختمة، ومكان ما وقفت، والمحفوظات. لو غيّرت موبايلك، كله يرجع معاك.', style: SK.t(12.5, c: SK.text2, h: 1.6)),
          const SizedBox(height: 12),
          if (a.ready) GoogleButton(busy: a.busy, onTap: () => signInFlow(context)) else Text('الدخول محتاج إنترنت', style: SK.t(12.5, c: SK.text3)),
        ]),
      );
    }
    return Glass(
      radius: 22,
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 6),
      child: Column(children: [
        Row(children: [
          Ico('cloud', size: 20, color: SK.lilac),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(u.email ?? 'حساب Google', maxLines: 1, overflow: TextOverflow.ellipsis, style: SK.t(14.5)),
              Text(a.busy ? 'بنحفظ…' : (a.lastSync == null ? 'لسه ماتحفظش' : 'متحفظ ${_ago(a.lastSync!)}'), style: SK.t(11.5, c: a.error != null ? const Color(0xFFFF8A8A) : SK.text3)),
            ]),
          ),
          TextButton(onPressed: a.busy ? null : a.backup, child: Text('احفظ دلوقتي', style: SK.t(13, c: SK.candle))),
        ]),
        const Divider(color: SK.sep, height: 14),
        Row(children: [
          TextButton.icon(onPressed: a.signOut, icon: const Ico('logout', size: 16, color: SK.text2), label: Text('خروج', style: SK.t(13, c: SK.text2))),
          const Spacer(),
          TextButton(onPressed: _confirmDelete, child: Text('مسح الحساب', style: SK.t(12.5, c: const Color(0xFFFF8A8A)))),
        ]),
      ]),
    );
  }

  Future<void> _rename() async {
    final c = TextEditingController(text: Settings.I.name);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: SK.plum,
        title: Text('اسمك', style: SK.t(18)),
        content: TextField(controller: c, autofocus: true, style: SK.t(16), decoration: InputDecoration(hintText: 'هنناديك بيه', hintStyle: SK.t(14, c: SK.text3))),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: Text('حفظ', style: SK.t(15, c: SK.lilac)))],
      ),
    );
    if (v != null) {
      Settings.I.name = v;
      await Settings.I.save();
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Settings.I;
    final top = MediaQuery.paddingOf(context).top;
    final prayedNow = s.prayedToday.values.where((v) => v).length;
    void push(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w)).then((_) => setState(() {}));
    final hour = DateTime.now().hour;
    final greet = hour < 12 ? 'صباح الخير' : (hour < 18 ? 'نهارك سعيد' : 'مساء النور');

    Widget stat(String value, String label, String icon) => Expanded(
          child: Glass(
            radius: 22,
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
            child: Column(children: [
              Ico(icon, size: 20, color: SK.candle),
              const SizedBox(height: 6),
              Text(value, style: SK.t(24, w: FontWeight.w300)),
              Text(label, textAlign: TextAlign.center, style: SK.t(11, c: SK.text3)),
            ]),
          ),
        );

    Widget row(String icon, String title, String sub, VoidCallback onTap) => InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 58,
            child: Row(children: [
              LilacGlass(radius: 12, padding: const EdgeInsets.all(8), child: Ico(icon, size: 17, color: SK.lilacSoft)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [Text(title, style: SK.t(15)), if (sub.isNotEmpty) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: SK.t(11.5, c: SK.text3))])),
              const Ico('fwd', size: 16, color: SK.text3),
            ]),
          ),
        );

    Widget group(List<Widget> rows) => Glass(
          radius: 22,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Column(children: [
            for (var i = 0; i < rows.length; i++) Container(decoration: BoxDecoration(border: i < rows.length - 1 ? const Border(bottom: BorderSide(color: SK.sep)) : null), child: rows[i]),
          ]),
        );

    return Scaffold(
      body: Stack(children: [
        Positioned.fill(child: LivingBackground(image: 'assets/bg/profile.jpg', scroll: sc, orbAt: top + 70)),
        CustomScrollView(controller: sc, physics: const BouncingScrollPhysics(), slivers: [
          SliverToBoxAdapter(child: SizedBox(height: top + 64)),
          SliverToBoxAdapter(
            child: Column(children: [
              // avatar: the mark inside a glowing lens
              GestureDetector(
                onTap: _rename,
                child: Container(
                  width: 104,
                  height: 104,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: SK.lilac.withValues(alpha: 0.45), width: 1.2),
                    gradient: const RadialGradient(colors: [Color(0x553B2A6B), Color(0x22120A1C)]),
                    boxShadow: [BoxShadow(color: SK.candle.withValues(alpha: 0.18), blurRadius: 40, spreadRadius: 2)],
                  ),
                  alignment: Alignment.center,
                  child: Account.I.user?.photoURL != null
                      ? CircleAvatar(radius: 50, backgroundImage: NetworkImage(Account.I.user!.photoURL!))
                      : s.name.isEmpty
                      ? ShaderMask(
                          blendMode: BlendMode.srcIn,
                          shaderCallback: (r) => LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [SK.pearl, SK.lilac]).createShader(r),
                          child: Image.asset('assets/brand/logo.png', width: 74),
                        )
                      : Text(s.name.characters.first, style: SK.t(42, w: FontWeight.w200)),
                ),
              ),
              const SizedBox(height: 12),
              Text(greet, style: SK.t(13, c: SK.lilac)),
              GestureDetector(onTap: _rename, child: Text(s.name.isEmpty ? 'اكتب اسمك' : s.name, style: SK.t(28, w: FontWeight.w200))),
              const SizedBox(height: 4),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Ico('pin', size: 14, color: SK.text3),
                const SizedBox(width: 4),
                Text('${s.city} · ${Account.I.signedIn ? 'سجلّك متحفظ على حسابك' : 'من غير حساب'}', style: SK.t(12, c: SK.text3)),
              ]),
              const SizedBox(height: 22),
            ]),
          ),
          SliverToBoxAdapter(
            child: Sheet(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                // First visit: an invitation instead of three cold zeros.
                if (s.totalPrayed == 0 && s.streak == 0)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [SK.candle.withValues(alpha: 0.12), Colors.white.withValues(alpha: 0.03)]),
                      border: Border.all(color: SK.candle.withValues(alpha: 0.3)),
                    ),
                    child: Row(children: [
                      const Ico('flame', size: 26, color: SK.candle),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('ابدأ سجلّك النهارده', style: SK.t(17)),
                          const SizedBox(height: 2),
                          Text('علّم على كل صلاة تصلّيها من تحت، وسكينة هتعدّلك الأيام المتتالية من غير ما تفكّر.', style: SK.t(12.5, c: SK.text2, h: 1.6)),
                        ]),
                      ),
                    ]),
                  )
                else
                  Row(children: [
                    stat('${s.streak}', 'يوم متتالي\nبالخمس صلوات', 'flame'),
                    const SizedBox(width: 8),
                    stat('$prayedNow/5', 'صلوات\nالنهارده', 'check'),
                    const SizedBox(width: 8),
                    stat('${s.totalPrayed}', 'صلاة سجّلتها\nمن البداية', 'star'),
                  ]),
                const SizedBox(height: 12),
                // today's five, as a calm row of lights
                Glass(
                  radius: 22,
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                    for (final p in [Prayer.fajr, Prayer.dhuhr, Prayer.asr, Prayer.maghrib, Prayer.isha])
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          s.markPrayed(p.name, !(s.prayedToday[p.name] ?? false));
                          setState(() {});
                        },
                        child: Column(children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: (s.prayedToday[p.name] ?? false) ? SK.candle.withValues(alpha: 0.9) : Colors.white.withValues(alpha: 0.06),
                              border: Border.all(color: Colors.white24),
                              boxShadow: (s.prayedToday[p.name] ?? false) ? [BoxShadow(color: SK.candle.withValues(alpha: 0.5), blurRadius: 14)] : null,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(prayerNames[p]!, style: SK.t(11.5, c: SK.text2)),
                        ]),
                      ),
                  ]),
                ),
                const SizedBox(height: 12),
                Row(children: [
                  stat(arabicDigits(khatmas), 'ختمة\nخلّصتها', 'quran'),
                  const SizedBox(width: 8),
                  stat(arabicDigits(s.ayahBookmarks.length), 'آية\nمحفوظة', 'bookmark'),
                  const SizedBox(width: 8),
                  stat(arabicDigits(s.tasbihTotal), 'تسبيحة\nفي السبحة', 'beads'),
                ]),
                Padding(padding: const EdgeInsets.fromLTRB(8, 16, 8, 6), child: Text('حسابك', style: SK.t(12, c: SK.text3))),
                _account(),
                Padding(padding: const EdgeInsets.fromLTRB(8, 16, 8, 6), child: Text('إعداداتك', style: SK.t(12, c: SK.text3))),
                group([
                  row('sound', 'صوت الأذان', voiceTitle(s.adhanVoice), () => push(const AdhanVoicesScreen())),
                  row('bell', 'الأذان والإقامة والتنبيهات', '', () => push(const AlertsSettings())),
                  row('sliders', 'طريقة الحساب ودقة المواقيت', methods[s.method] ?? '', () => push(const CalcSettings())),
                  row('pin', 'الموقع', s.city, () => push(const LocationSettings())),
                ]),
                Padding(padding: const EdgeInsets.fromLTRB(8, 16, 8, 6), child: Text('أكتر', style: SK.t(12, c: SK.text3))),
                group([
                  row('loop', 'قضاء الصلوات', 'فاضل ${s.qada.fold(0, (a, b) => a + b)}', () => push(const QadaScreen())),
                  row('share', 'شارك سكينة', 'الدال على الخير كفاعله', shareApp),
                  row('info', 'عن سكينة', 'المطوّر، والتواصل، والمصادر', () => push(const AboutScreen())),
                ]),
                const SizedBox(height: 16),
                Center(child: Text('سكينة ${arabicDigitsStr(appVersion)} · من غير إعلانات، ومن غير تتبّع', style: SK.t(11, c: SK.text3))),
              ]),
            ),
          ),
        ]),
        Positioned(top: top + 10, right: 16, child: GestureDetector(onTap: () => Navigator.pop(context), child: Glass(radius: 999, tint: const Color(0x5C120A1C), padding: const EdgeInsets.all(10), child: const Ico('back', size: 18)))),
      ]),
    );
  }
}
