import 'package:flutter_test/flutter_test.dart';
import 'package:sakina/data/places.dart';

/// The places database: offline area names, each country's method, and search.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await Places.load();
  });

  test('offline area names from coordinates', () {
    expect(Places.nearest(29.9602, 31.2569)?.name, 'المعادي');
    expect(Places.nearest(30.0444, 31.2357)?.gov, 'القاهرة'); // downtown: the exact area (باب اللوق)
    expect(Places.nearest(21.5433, 39.1728)?.country, 'السعودية'); // central Jeddah: its district
    expect(Places.nearest(0, 0), isNull); // far from any place
  });

  test('each country takes its own calculation method', () {
    String? m(double lat, double lng) => Places.countryAt(lat, lng)?.method;
    expect(m(30.04, 31.24), 'egyptian'); // Cairo
    expect(m(24.71, 46.67), 'umm_al_qura'); // Riyadh
    expect(m(29.37, 47.98), 'kuwait'); // Kuwait City
    expect(m(25.20, 55.27), 'dubai'); // Dubai
    expect(m(25.29, 51.53), 'qatar'); // Doha
    expect(m(31.95, 35.93), 'muslim_world_league'); // Amman
  });

  test('search: name first, home country first, word starts only', () {
    expect(Places.search('المعادي').first.name, 'المعادي');
    expect(Places.search('maadi').first.name, 'المعادي');
    expect(Places.search('جده').first.name, 'جدة');
    expect(Places.search('جده').any((p) => p.name.contains('المستجدة')), isFalse);
    expect(Places.search('الرياض').first.country, 'السعودية');
  });
}
