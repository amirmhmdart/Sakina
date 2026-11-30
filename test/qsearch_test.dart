import 'package:flutter_test/flutter_test.dart';
import 'package:sakina/data/quran.dart';
import 'package:sakina/screens/quran_screens.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Qur\'an search: references and words', () async {
    final all = await Quran.load();
    expect(QSearch.find(all, '2:255'), [(2, 255)]);
    expect(QSearch.find(all, '٢:٢٥٥'), [(2, 255)]);
    expect(QSearch.find(all, 'البقرة 255'), [(2, 255)]);
    expect(QSearch.find(all, 'الحي القيوم').contains((2, 255)), true);
    expect(QSearch.find(all, 'قل هو الله احد').first, (112, 1));
    expect(QSearch.find(all, 'إنا أعطيناك الكوثر').first, (108, 1));
    expect(QSearch.find(all, 'وأقيموا الصلاة وآتوا الزكاة').isNotEmpty, true);
    expect(QSearch.find(all, 'سورة').length <= QSearch.limit, true);
  });
}
