import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:matchdeportivo_app/utils/geocodificacion.dart';

void main() {
  const punto = LatLng(-33.45, -70.66);

  group('ubicacionDesdeReverse', () {
    test('arma calle y número, y toma la comuna', () {
      final u = ubicacionDesdeReverse(punto, {
        'name': 'Cancha',
        'address': {'road': 'Av. Matta', 'house_number': '123', 'suburb': 'Santiago'},
      });
      expect(u.direccion, 'Av. Matta 123');
      expect(u.comuna, 'Santiago');
      expect(u.punto, punto);
    });

    test('sin calle usa el nombre del lugar', () {
      final u = ubicacionDesdeReverse(punto, {
        'name': 'Cancha Los Aromos',
        'address': {'city': 'Ñuñoa'},
      });
      expect(u.direccion, 'Cancha Los Aromos');
      expect(u.comuna, 'Ñuñoa');
    });

    test('respuesta sin address no falla', () {
      final u = ubicacionDesdeReverse(punto, {});
      expect(u.direccion, '');
      expect(u.comuna, '');
    });
  });

  group('ubicacionDesdeBusqueda', () {
    test('conserva el número que escribió la persona', () {
      final u = ubicacionDesdeBusqueda(
        {'lat': '-33.4', 'lon': '-70.6', 'address': {'road': 'Irarrázaval', 'town': 'Ñuñoa'}},
        numeroForzado: '2500',
      );
      expect(u, isNotNull);
      expect(u!.direccion, 'Irarrázaval 2500');
      expect(u.punto.latitude, -33.4);
    });

    test('descarta resultados sin coordenadas válidas', () {
      expect(ubicacionDesdeBusqueda({'lat': 'x', 'lon': '1'}), isNull);
      expect(ubicacionDesdeBusqueda({'lat': '0', 'lon': '0'}), isNull);
    });

    test('sin address cae al primer tramo de display_name', () {
      final u = ubicacionDesdeBusqueda({'lat': '-33.4', 'lon': '-70.6', 'display_name': 'Parque Bustamante, Providencia'});
      expect(u!.direccion, 'Parque Bustamante');
    });
  });
}
