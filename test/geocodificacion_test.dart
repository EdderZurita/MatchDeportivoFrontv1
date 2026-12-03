import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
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

  group('ubicacionDesdeMapTiler', () {
    test('calle con número y comuna desde context', () {
      final u = ubicacionDesdeMapTiler({
        'text': 'Avenida Matta',
        'address': '123',
        'place_type': ['address'],
        'center': [-70.64, -33.46],
        'context': [
          {'id': 'county.1', 'text': 'Santiago'},
          {'id': 'municipality.2', 'text': 'Santiago Centro'},
        ],
      });
      expect(u!.direccion, 'Avenida Matta 123');
      expect(u.comuna, 'Santiago Centro');
      expect(u.punto.latitude, -33.46);
      expect(u.punto.longitude, -70.64);
    });

    test('un lugar sin número usa su nombre', () {
      final u = ubicacionDesdeMapTiler({
        'text': 'Cancha Los Aromos',
        'place_type': ['poi'],
        'center': [-70.6, -33.4],
      });
      expect(u!.direccion, 'Cancha Los Aromos');
      expect(u.comuna, '');
    });

    test('si el resultado es una comuna, ese es su nombre', () {
      final u = ubicacionDesdeMapTiler({
        'text': 'Ñuñoa',
        'place_type': ['municipality'],
        'center': [-70.6, -33.45],
      });
      expect(u!.comuna, 'Ñuñoa');
    });

    test('sin coordenadas válidas devuelve null', () {
      expect(ubicacionDesdeMapTiler({'text': 'X'}), isNull);
      expect(ubicacionDesdeMapTiler({'text': 'X', 'center': [0, 0]}), isNull);
    });
  });

  group('sugerirLugares', () {
    test('menos de 3 letras no consulta', () async {
      var llamadas = 0;
      final cliente = MockClient((_) async {
        llamadas++;
        return http.Response('{}', 200);
      });
      expect(await sugerirLugares('ab', cliente: cliente), isEmpty);
      expect(llamadas, 0);
    });

    test('pide solo Chile, con cercanía, y arma las sugerencias', () async {
      late Uri pedida;
      final cliente = MockClient((req) async {
        pedida = req.url;
        // Como responde el servicio real: bytes en UTF-8.
        return http.Response.bytes(
          utf8.encode(jsonEncode({
            'features': [
              {'text': 'Irarrázaval', 'address': '2500', 'center': [-70.6, -33.45], 'place_type': ['address']},
              {'text': 'sin centro'},
            ],
          })),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final r = await sugerirLugares('irarraz', cerca: const LatLng(-33.45, -70.66), cliente: cliente);
      expect(pedida.queryParameters['country'], 'cl');
      expect(pedida.queryParameters['proximity'], '-70.66,-33.45');
      expect(r.length, 1);
      expect(r.first.direccion, 'Irarrázaval 2500');
    });

    test('si el servicio responde error devuelve lista vacía', () async {
      final cliente = MockClient((_) async => http.Response('forbidden', 403));
      expect(await sugerirLugares('providencia', cliente: cliente), isEmpty);
    });
  });
}
