import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme.dart';
import 'more.dart';

class NearbyMosques extends StatelessWidget {
  const NearbyMosques({super.key});

  Future<void> _openMaps(BuildContext context) async {
    final url = Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': 'مساجد بالقرب مني',
    });
    try {
      if (await launchUrl(url, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // Show the same feedback if Android has no handler for the link.
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّر فتح خرائط Google.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => FeaturePage(
        title: 'المساجد القريبة',
        image: 'assets/bg/asr.jpg',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('تعرض خرائط Google نتائج البحث حسب موقعك وتغطية المنطقة.',
                style: SK.t(14, c: SK.text2)),
            const SizedBox(height: 12),
            GlassButton('ابحث عن مساجد في خرائط Google',
                onTap: () => _openMaps(context)),
          ],
        ),
      );
}
