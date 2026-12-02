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

  group('renovación automática del token', () {
    const vencido = '{"code":"sesion_expirada"}';

    // Cliente con token en memoria; el servidor acepta solo 'nuevo'.
    ({ApiClient api, List<String> vistos, List<int> avisos}) montar(
      Future<bool?> Function(void Function() poner) renovar,
    ) {
      var token = 'viejo';
      final vistos = <String>[];
      final avisos = <int>[];
      final api = ApiClient(
        baseUrl: 'https://api.test/api',
        obtenerToken: () async => token,
        alSesionExpirada: () async => avisos.add(1),
        renovarSesion: () => renovar(() => token = 'nuevo'),
        cliente: MockClient((req) async {
          final enviado = req.headers['Authorization'] ?? '';
          vistos.add(enviado);
          return enviado == 'Bearer nuevo' ? http.Response('{"ok":true}', 200) : http.Response(vencido, 401);
        }),
      );
      return (api: api, vistos: vistos, avisos: avisos);
    }

    test('renueva y repite la llamada una vez con el token nuevo', () async {
      final t = montar((poner) async {
        poner();
        return true;
      });

      final res = await t.api.get('/mis-cosas/');

      expect(res.statusCode, 200);
      expect(t.vistos, ['Bearer viejo', 'Bearer nuevo']);
      expect(t.avisos, isEmpty);
    });

    test('si el servidor rechaza la renovación, cierra la sesión una vez', () async {
      final t = montar((_) async => false);

      final res = await t.api.get('/mis-cosas/');

      expect(res.statusCode, 401);
      expect(t.vistos, ['Bearer viejo']);
      expect(t.avisos, hasLength(1));
    });

    test('si no se pudo saber (sin conexión), no cierra la sesión', () async {
      final t = montar((_) async => null);

      final res = await t.api.get('/mis-cosas/');

      expect(res.statusCode, 401);
      expect(t.avisos, isEmpty);
    });

    test('varias llamadas fallidas a la vez comparten una sola renovación', () async {
      var renovaciones = 0;
      final t = montar((poner) async {
        renovaciones++;
        await Future<void>.delayed(const Duration(milliseconds: 30));
        poner();
        return true;
      });

      final res = await Future.wait([t.api.get('/a/'), t.api.get('/b/'), t.api.get('/c/')]);

      expect(res.map((r) => r.statusCode), [200, 200, 200]);
      expect(renovaciones, 1);
      expect(t.avisos, isEmpty);
    });

    test('si el segundo intento también falla, no repite otra renovación', () async {
      var renovaciones = 0;
      final t = montar((_) async {
        renovaciones++;
        return true; // dice renovado pero el token sigue siendo 'viejo'
      });

      final res = await t.api.get('/mis-cosas/');

      expect(res.statusCode, 401);
      expect(renovaciones, 1);
      expect(t.vistos, ['Bearer viejo', 'Bearer viejo']);
    });

    test('un 401 con otro código no intenta renovar', () async {
      var renovaciones = 0;
      final api = ApiClient(
        baseUrl: 'https://api.test/api',
        obtenerToken: () async => 'viejo',
        renovarSesion: () async {
          renovaciones++;
          return true;
        },
        cliente: MockClient((_) async => http.Response('{"code":"credenciales_invalidas"}', 401)),
      );

      await api.post('/usuarios/cambiar-password/', cuerpo: {});

      expect(renovaciones, 0);
    });
  });
}
