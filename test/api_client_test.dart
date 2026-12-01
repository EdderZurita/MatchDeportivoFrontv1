import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:matchdeportivo_app/services/api_client.dart';

ApiClient _cliente(
  MockClient mock, {
  String? token = 'abc',
  Future<void> Function()? alSesionExpirada,
  Duration tiempoMaximo = const Duration(seconds: 30),
}) =>
    ApiClient(
      baseUrl: 'https://api.test/api',
      obtenerToken: () async => token,
      alSesionExpirada: alSesionExpirada,
      cliente: mock,
      tiempoMaximo: tiempoMaximo,
    );

void main() {
  test('arma la URL y manda JSON con el token cuando hay sesión', () async {
    late http.Request visto;
    final api = _cliente(MockClient((req) async {
      visto = req;
      return http.Response('{}', 200);
    }));

    await api.get('/actividades/');

    expect(visto.url.toString(), 'https://api.test/api/actividades/');
    expect(visto.headers['Authorization'], 'Bearer abc');
    expect(visto.headers['Content-Type'], startsWith('application/json'));
  });

  test('sin token no manda Authorization', () async {
    late http.Request visto;
    final api = _cliente(
      MockClient((req) async {
        visto = req;
        return http.Response('{}', 200);
      }),
      token: null,
    );

    await api.get('/actividades/');

    expect(visto.headers.containsKey('Authorization'), isFalse);
  });

  test('conSesion: false no manda el token aunque exista', () async {
    late http.Request visto;
    final api = _cliente(MockClient((req) async {
      visto = req;
      return http.Response('{}', 200);
    }));

    await api.post('/auth/token/', cuerpo: {'username': 'ana'}, conSesion: false);

    expect(visto.headers.containsKey('Authorization'), isFalse);
  });

  test('patch envía el cuerpo como JSON', () async {
    late http.Request visto;
    final api = _cliente(MockClient((req) async {
      visto = req;
      return http.Response('{}', 200);
    }));

    await api.patch('/usuarios/mi_perfil/', cuerpo: {'comuna': 'Ñuñoa'});

    expect(visto.method, 'PATCH');
    expect(jsonDecode(utf8.decode(visto.bodyBytes)), {'comuna': 'Ñuñoa'});
  });

  test('post y put envían el cuerpo como JSON', () async {
    final vistos = <http.Request>[];
    final api = _cliente(MockClient((req) async {
      vistos.add(req);
      return http.Response('{}', 200);
    }));

    await api.post('/a/', cuerpo: {'x': 1});
    await api.put('/a/1/', cuerpo: {'y': 'ñ'});

    expect(vistos[0].method, 'POST');
    expect(jsonDecode(vistos[0].body), {'x': 1});
    expect(vistos[1].method, 'PUT');
    expect(jsonDecode(utf8.decode(vistos[1].bodyBytes)), {'y': 'ñ'});
  });

  test('si el servidor no responde a tiempo, falla con TimeoutException', () async {
    final api = _cliente(
      MockClient((_) => Completer<http.Response>().future),
      tiempoMaximo: const Duration(milliseconds: 50),
    );

    await expectLater(api.get('/lento/'), throwsA(isA<TimeoutException>()));
  });

  group('sesión expirada (401)', () {
    test('estando con sesión, avisa una vez y devuelve la respuesta', () async {
      var avisos = 0;
      final api = _cliente(
        MockClient((_) async => http.Response('{"detail":"x"}', 401)),
        alSesionExpirada: () async => avisos++,
      );

      final res = await api.get('/amistades/');

      expect(res.statusCode, 401);
      expect(avisos, 1);
    });

    test('un 401 por otro motivo (código distinto) no cierra la sesión', () async {
      var avisos = 0;
      final api = _cliente(
        MockClient((_) async => http.Response('{"detail":"x","code":"credenciales_invalidas"}', 401)),
        alSesionExpirada: () async => avisos++,
      );

      final res = await api.post('/usuarios/eliminar-cuenta/', cuerpo: {'password': 'mala'});

      expect(res.statusCode, 401);
      expect(avisos, 0);
    });

    test('un 401 con código sesion_expirada sí avisa', () async {
      var avisos = 0;
      final api = _cliente(
        MockClient((_) async => http.Response('{"detail":"x","code":"sesion_expirada"}', 401)),
        alSesionExpirada: () async => avisos++,
      );

      await api.get('/amistades/');

      expect(avisos, 1);
    });

    test('sin token (visitante) no avisa', () async {
      var avisos = 0;
      final api = _cliente(
        MockClient((_) async => http.Response('{}', 401)),
        token: null,
        alSesionExpirada: () async => avisos++,
      );

      await api.get('/amistades/');

      expect(avisos, 0);
    });

    test('con otras respuestas no avisa', () async {
      var avisos = 0;
      final api = _cliente(
        MockClient((_) async => http.Response('{}', 403)),
        alSesionExpirada: () async => avisos++,
      );

      await api.get('/admin/logs/');

      expect(avisos, 0);
    });

    test('varios 401 a la vez avisan una sola vez', () async {
      var avisos = 0;
      final api = _cliente(
        MockClient((_) async => http.Response('{}', 401)),
        alSesionExpirada: () async {
          avisos++;
          await Future<void>.delayed(const Duration(milliseconds: 30));
        },
      );

      await Future.wait([api.get('/a/'), api.get('/b/'), api.get('/c/')]);

      expect(avisos, 1);
    });
  });
}
