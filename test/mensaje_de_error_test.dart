import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:matchdeportivo_app/services/api_service.dart';

http.Response _respuesta(int codigo, [Object? cuerpo]) => http.Response.bytes(
      utf8.encode(cuerpo == null ? '' : jsonEncode(cuerpo)),
      codigo,
    );

void main() {
  group('mensajeDeError', () {
    test('401 pide volver a iniciar sesión', () {
      final msg = ApiService.mensajeDeError(_respuesta(401, {'detail': 'Token inválido'}));
      expect(msg, contains('sesión'));
      expect(msg, contains('iniciar sesión'));
      expect(msg, isNot(contains('Token')));
    });

    test('429 pide esperar', () {
      expect(ApiService.mensajeDeError(_respuesta(429)), contains('Espera un momento'));
    });

    test('5xx nunca muestra texto técnico del servidor', () {
      final msg = ApiService.mensajeDeError(_respuesta(500, {'detail': 'Traceback ...'}));
      expect(msg, contains('Inténtalo de nuevo'));
      expect(msg, isNot(contains('Traceback')));
    });

    test('usa el detail del servidor cuando viene', () {
      expect(ApiService.mensajeDeError(_respuesta(403, {'detail': 'Solo puedes escribir a tus amigos.'})),
          'Solo puedes escribir a tus amigos.');
    });

    test('si no hay detail, usa el primer error de campo', () {
      expect(ApiService.mensajeDeError(_respuesta(400, {'email': ['Correo inválido.']})), 'Correo inválido.');
    });

    test('403 y 404 sin cuerpo usan frases propias', () {
      expect(ApiService.mensajeDeError(_respuesta(403)), 'No tienes permiso para hacer esto.');
      expect(ApiService.mensajeDeError(_respuesta(404)), 'No encontramos lo que buscabas.');
    });

    test('cuerpo ilegible: devuelve el mensaje por defecto indicado', () {
      final res = http.Response('<html>', 400);
      expect(ApiService.mensajeDeError(res, 'No se pudo enviar.'), 'No se pudo enviar.');
    });
  });
}
