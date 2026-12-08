import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/quran.dart' show arabicDigits;
import '../theme.dart';
import 'more.dart';

final _publisherPage = Uri.https('easyquran.com', '/ar/hafs-download-page/');

class TajweedPdfLibrary extends StatefulWidget {
  const TajweedPdfLibrary({super.key});

  @override
  State<TajweedPdfLibrary> createState() => _TajweedPdfLibraryState();
}

class _TajweedPdfLibraryState extends State<TajweedPdfLibrary> {
  static const _channel = MethodChannel('sakina/tajweed_pdf');
  static const _source = String.fromEnvironment(
    'SAKINA_TAJWEED_PDF_URL',
    defaultValue: 'https://www.assabile.com/media/pdf-mushaf/tajwid-hafs/tajwid-hafs.pdf',
  );
  static const _pages = int.fromEnvironment('SAKINA_TAJWEED_PDF_PAGES', defaultValue: 685);
  late final _saved = getApplicationSupportDirectory().then(
    (folder) => File('${folder.path}/tajweed/tajweed-hafs.pdf'),
  );
  final _client = http.Client();
  bool _busy = false;

  @override
  void dispose() {
    _client.close();
    super.dispose();
  }

  Future<void> _downloadOrOpen(Uri source) async {
    if (_busy) return;
    setState(() => _busy = true);
    File? partial;
    try {
      final saved = await _saved;
      if (!await saved.exists()) {
        await saved.parent.create(recursive: true);
        partial = File('${saved.path}.download');
        final response = await _client.send(http.Request('GET', source))
            .timeout(const Duration(seconds: 30));
        if (response.statusCode != 200) throw const FormatException('PDF response');
        final sink = partial.openWrite();
        try {
          var bytes = 0;
          await for (final chunk in response.stream.timeout(const Duration(seconds: 30))) {
            bytes += chunk.length;
            if (bytes > 220 * 1024 * 1024) throw const FormatException('PDF size');
            sink.add(chunk);
          }
        } finally {
          await sink.close();
        }
        final data = await _channel.invokeMapMethod<String, Object?>(
          'page', {'path': partial.path, 'page': 0},
        );
        if (data?['pages'] != _pages) throw const FormatException('PDF page count');
        await partial.rename(saved.path);
      }
      if (mounted) {
        await Navigator.push<void>(context, MaterialPageRoute(
          builder: (_) => _TajweedPdfViewer(filePath: saved.path),
        ));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر تنزيل المصحف. اتأكد من الاتصال وحاول تاني.')),
        );
      }
    } finally {
      if (partial != null && await partial.exists()) await partial.delete();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pick(BuildContext context) async {
    try {
      final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
      final path = files.firstOrNull?.path;
      if (path == null || !context.mounted) return;
      final cache = await getTemporaryDirectory();
      final folder = await cache.createTemp('tajweed-');
      try {
        final file = await File(path).copy('${folder.path}/mushaf.pdf');
        if (context.mounted) {
          await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => _TajweedPdfViewer(filePath: file.path)));
        }
      } finally {
        await folder.delete(recursive: true);
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّر فتح ملف PDF. جرّب تختاره تاني.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final source = Uri.tryParse(_source);
    final canDownload = source != null && source.scheme == 'https' && source.host.isNotEmpty;
    return FeaturePage(
      title: 'مصحف التجويد',
      image: 'assets/bg/isha.jpg',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('اقرأ صفحات مصحف التجويد الأصلية، وكبّر الصفحة بإصبعين.', style: SK.t(14, c: SK.text2)),
        const SizedBox(height: 12),
        if (_busy) const LinearProgressIndicator(),
        if (canDownload) ...[
          Text('رواية حفص · طبعة دار المعرفة. الملف الكامل حوالي ١٦٥ ميجابايت.',
              style: SK.t(12, c: SK.text3)),
          FutureBuilder<File>(
            future: _saved,
            builder: (context, snapshot) {
              final file = snapshot.data;
              if (file == null) return const SizedBox.shrink();
              return GlassButton(
                _busy ? 'جارٍ تجهيز المصحف…' : file.existsSync() ? 'افتح مصحف التجويد' : 'نزّل مصحف التجويد',
                onTap: () => _downloadOrOpen(source),
              );
            },
          ),
          TextButton(
            onPressed: () => launchUrl(
              Uri.https('ar.assabile.com', '/telecharger-le-coran-pdf/tajwid-hafs'),
              mode: LaunchMode.externalApplication,
            ),
            child: const Text('مصدر الملف: السبيل'),
          ),
        ],
        GlassButton('افتح ملف PDF من جهازك', onTap: () => _pick(context)),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () async {
            if (await launchUrl(_publisherPage, mode: LaunchMode.externalApplication) || !context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّر فتح موقع دار المعرفة.')));
          },
          child: const Text('صفحات رواية حفص على موقع دار المعرفة'),
        ),
      ]),
    );
  }
}

class _TajweedPdfViewer extends StatefulWidget {
  const _TajweedPdfViewer({required this.filePath});
  final String filePath;

  @override
  State<_TajweedPdfViewer> createState() => _TajweedPdfViewerState();
}

class _TajweedPdfViewerState extends State<_TajweedPdfViewer> {
  static const _channel = MethodChannel('sakina/tajweed_pdf');
  int _page = 0;
  late Future<Map<String, Object?>> _render = _load(0);

  Future<Map<String, Object?>> _load(int index) async =>
      (await _channel.invokeMapMethod<String, Object?>(
        'page', {'path': widget.filePath, 'page': index},
      ))!;

  void _go(int page) {
    setState(() {
      _page = page;
      _render = _load(page);
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _render,
    builder: (context, snapshot) {
      final data = snapshot.connectionState == ConnectionState.done ? snapshot.data : null;
      final pages = data?['pages'] as int?;
      return Scaffold(
        backgroundColor: const Color(0xFFE8E1D7),
        appBar: AppBar(title: Text(pages == null
          ? 'مصحف التجويد'
          : 'مصحف التجويد · ${arabicDigits(_page + 1)} من ${arabicDigits(pages)}')),
        body: Center(child: snapshot.hasError
          ? const Text('تعذّر قراءة ملف PDF.', style: TextStyle(color: Color(0xFF40322C)))
          : data == null
            ? const CircularProgressIndicator()
            : InteractiveViewer(
                key: ValueKey(_page),
                maxScale: 4,
                child: Image.memory(data['image'] as Uint8List, fit: BoxFit.contain),
              )),
        bottomNavigationBar: Material(
          color: SK.bg,
          child: SafeArea(child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            TextButton(onPressed: pages != null && _page > 0 ? () => _go(_page - 1) : null, child: const Text('الصفحة السابقة')),
            TextButton(onPressed: pages != null && _page + 1 < pages ? () => _go(_page + 1) : null, child: const Text('الصفحة التالية')),
          ])),
        ),
      );
    },
  );
}
