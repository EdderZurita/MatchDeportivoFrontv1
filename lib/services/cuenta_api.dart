import 'dart:convert';
import 'api_service.dart';

/// Operaciones de la cuenta de quien tiene la sesión abierta.
class CuentaApi {
  CuentaApi._();

  /// Cambia la contraseña. Devuelve `{'exito': bool, 'detail': texto para mostrar}`.
  static Future<Map<String, dynamic>> cambiarPassword({required String actual, required String nueva}) async {
    try {
      final res = await ApiService.cliente.post(
        '/usuarios/cambiar-password/',
        cuerpo: {'password_actual': actual, 'password_nueva': nueva},
        tiempoMaximo: const Duration(seconds: 40),
      );
      if (res.statusCode == 200) {
        // El servidor cerró las demás sesiones y entrega tokens nuevos para este teléfono.
        try {
          final datos = jsonDecode(utf8.decode(res.bodyBytes));
          if (datos is Map && datos['access'] is String && datos['refresh'] is String) {
            await ApiService.saveTokens(access: datos['access'], refresh: datos['refresh']);
          }
        } catch (_) {}
        return {'exito': true, 'detail': 'Tu contraseña fue actualizada.'};
      }
      return {
        'exito': false,
        'detail': ApiService.mensajeDeError(res, 'No se pudo cambiar la contraseña. Inténtalo de nuevo.'),
      };
    } catch (_) {
      return {'exito': false, 'detail': ApiService.sinConexion};
    }
  }
}
