import 'package:flutter_test/flutter_test.dart';
import 'package:matchdeportivo_app/utils/regiones_chile.dart';

void main() {
  test('hay 16 regiones y 346 comunas', () {
    expect(comunasPorRegion.length, 16);
    final total = comunasPorRegion.values.fold<int>(0, (suma, l) => suma + l.length);
    expect(total, 346);
  });

  test('ninguna comuna se repite entre regiones', () {
    final todas = comunasPorRegion.values.expand((l) => l).toList();
    expect(todas.toSet().length, todas.length);
  });

  test('la región por defecto existe', () {
    expect(comunasPorRegion.containsKey(regionPorDefecto), isTrue);
  });
}
