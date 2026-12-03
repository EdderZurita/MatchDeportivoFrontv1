// ignore_for_file: avoid_print

import 'package:flutter/foundation.dart';
import 'dart:convert';
import 'api_service.dart';

/// Herramientas del administrador.
class AdminApi {
  AdminApi._();

  static Future<List<dynamic>> getLogsSistema({String? modulo, String? nivel}) async {
    try {
      String query = '';
      if (modulo != null && modulo.isNotEmpty) query += 'modulo=$modulo&';
      if (nivel != null && nivel.isNotEmpty) query += 'nivel=$nivel&';

      final res = await ApiService.cliente.get('/admin/logs/?$query');

      // Logs de diagnóstico en la consola de Flutter
      debugPrint('--> [LOGS HTTP] Status: ${res.statusCode}');
      debugPrint('--> [LOGS HTTP] Body: ${res.body}');

      if (res.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));

        // Manejo de respuesta paginada de Django REST Framework
        if (decoded is Map<String, dynamic> && decoded.containsKey('results')) {
          return decoded['results'] as List<dynamic>;
        }
        if (decoded is List) {
          return decoded;
        }
      }
      return [];
    } catch (e, stack) {
      debugPrint('--> [LOGS ERROR]: $e');
      debugPrint(stack.toString());
      return [];
    }
  }

  static Future<dynamic> cambiarEstadoCuenta({
    required int usuarioId,
    required String motivo,
  }) async {
    try {
      final res = await ApiService.cliente.post('/usuarios/$usuarioId/cambiar-estado-cuenta/', cuerpo: {'motivo': motivo});

      if (res.statusCode == 200) {
        return {'exito': true, 'data': jsonDecode(utf8.decode(res.bodyBytes))};
      }
      return {'exito': false, 'error': ApiService.mensajeDeError(res, 'No se pudo cambiar el estado de la cuenta. Inténtalo de nuevo.')};
    } catch (_) {
      return {'exito': false, 'error': ApiService.sinConexion};
    }
  }
}
