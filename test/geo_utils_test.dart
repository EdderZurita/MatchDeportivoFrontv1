import 'package:flutter_test/flutter_test.dart';
import 'package:matchdeportivo_app/utils/geo_utils.dart';

void main() {
  group('calcularDistanciaHaversine', () {
    test('el mismo punto está a 0 km', () {
      expect(GeoUtils.calcularDistanciaHaversine(-33.45, -70.66, -33.45, -70.66), 0);
    });

    test('Santiago a Valparaíso queda cerca de 100 km en línea recta', () {
      final km = GeoUtils.calcularDistanciaHaversine(-33.4489, -70.6693, -33.0472, -71.6127);
      expect(km, inInclusiveRange(90, 110));
    });

    test('la distancia es la misma en ambos sentidos', () {
      final ida = GeoUtils.calcularDistanciaHaversine(-33.45, -70.66, -36.82, -73.05);
      final vuelta = GeoUtils.calcularDistanciaHaversine(-36.82, -73.05, -33.45, -70.66);
      expect(ida, closeTo(vuelta, 1e-9));
    });
  });

  group('formatearDistancia', () {
    test('menos de 1 km se muestra en metros', () {
      expect(GeoUtils.formatearDistancia(0.85), '850 m');
    });

    test('desde 1 km se muestra con un decimal', () {
      expect(GeoUtils.formatearDistancia(2.44), '2.4 km');
    });
  });
}
