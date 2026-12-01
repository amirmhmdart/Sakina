import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/places.dart';
import '../data/settings.dart';
import '../theme.dart';
import '../widgets/ico.dart';

/// «مكانك»: one search across every area and city in the Arab world, or a quick browse
/// (your country first: its governorates as chips, then that governorate's places).
Future<City?> pickPlace(BuildContext context) => showModalBottomSheet<City>(
      context: context,
      backgroundColor: const Color(0xFF160C24),
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => const PlacePicker(),
    );

class PlacePicker extends StatefulWidget {
  const PlacePicker({super.key});
  @override
  State<PlacePicker> createState() => _PlacePickerState();
}

class _PlacePickerState extends State<PlacePicker> {
  final _q = TextEditingController();
  String q = '';
  Country? country;
  Gov? gov;
  bool ready = false;

  @override
  void initState() {
    super.initState();
    Places.load().then((list) {
      if (!mounted) return;
      setState(() {
        country = Places.countryAt(Settings.I.lat, Settings.I.lng) ?? list.first;
        ready = true;
      });
    });
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  void _pick(Place p) {
    HapticFeedback.selectionClick();
    Navigator.pop(context, p.city);
  }

  Widget _chip(String label, bool on, VoidCallback onTap) => GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: on ? kGlassOn : Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: on ? kGlassOnEdge : Colors.white.withValues(alpha: 0.08)),
          ),
          child: Text(label, style: SK.t(13.5, w: on ? FontWeight.w600 : FontWeight.w400, c: on ? SK.pearl : SK.text2)),
        ),
      );

  Widget _row(Place p, {bool showWhere = true}) => InkWell(
        onTap: () => _pick(p),
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
          child: Row(children: [
            Ico('pin', size: 17, color: SK.lilac),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.name, style: SK.t(15.5)),
                if (showWhere) Text(p.where, style: SK.t(12, c: SK.text3)),
              ]),
            ),
          ]),
        ),
      );

  Widget _results() {
    final r = Places.search(q);
    if (r.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 40),
        child: Text('مالقيناش «$q»\nجرّب اسم المدينة أو المحافظة', textAlign: TextAlign.center, style: SK.t(14, c: SK.text3, h: 1.7)),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: r.length,
      separatorBuilder: (_, _) => const Divider(height: 1, color: SK.sep),
      itemBuilder: (_, i) => _row(r[i]),
    );
  }

  Widget _browse() {
    final c = country!;
    final g = gov;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: 40,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: Places.all!.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (_, i) {
            final x = Places.all![i];
            return Center(child: _chip(x.name, x == c, () => setState(() {
                  country = x;
                  gov = null;
                })));
          },
        ),
      ),
      const SizedBox(height: 16),
      if (g == null) ...[
        Text('المحافظات', style: SK.t(12.5, c: SK.text3)),
        const SizedBox(height: 10),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 24),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final x in c.govs) _chip(x.name, false, () => setState(() => gov = x)),
            ]),
          ),
        ),
      ] else ...[
        // where you are in the browse: tap to go back to the governorates
        GestureDetector(
          onTap: () => setState(() => gov = null),
          behavior: HitTestBehavior.opaque,
          child: Row(children: [
            const Ico('back', size: 16, color: SK.text2),
            const SizedBox(width: 8),
            Text(c.name, style: SK.t(13.5, c: SK.text2)),
            Text('  ›  ', style: SK.t(13.5, c: SK.text3)),
            Expanded(child: Text(g.name, style: SK.t(13.5, w: FontWeight.w600), overflow: TextOverflow.ellipsis)),
          ]),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.only(bottom: 24),
            itemCount: g.places.length,
            separatorBuilder: (_, _) => const Divider(height: 1, color: SK.sep),
            itemBuilder: (_, i) => _row(g.places[i], showWhere: false),
          ),
        ),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    final kb = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: kb),
      child: SizedBox(
        height: h * 0.86 - kb * 0.5,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('مكانك', style: SK.t(22, w: FontWeight.w300)),
            const SizedBox(height: 2),
            Text('اكتب اسم منطقتك أو مدينتك، أو اختار من بلدك', style: SK.t(12.5, c: SK.text3)),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
              ),
              child: Row(children: [
                const Ico('search', size: 18, color: SK.text3),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _q,
                    onChanged: (v) => setState(() => q = v.trim()),
                    textInputAction: TextInputAction.search,
                    style: SK.t(15.5),
                    decoration: InputDecoration(border: InputBorder.none, hintText: 'المعادي، جدة، إربد…', hintStyle: SK.t(15, c: SK.text3)),
                  ),
                ),
                if (q.isNotEmpty)
                  GestureDetector(
                    onTap: () => setState(() {
                      _q.clear();
                      q = '';
                    }),
                    child: const Ico('close', size: 17, color: SK.text3),
                  ),
              ]),
            ),
            const SizedBox(height: 14),
            Expanded(
              child: !ready
                  ? Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: SK.lilac)))
                  : (q.isNotEmpty ? _results() : _browse()),
            ),
          ]),
        ),
      ),
    );
  }
}
