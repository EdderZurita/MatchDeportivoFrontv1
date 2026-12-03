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

  static Future<Map<String, dynamic>> solicitarCodigoRecuperacion(String email) async {
    try {
      final res = await ApiService.cliente.post('/auth/solicitar-recuperacion/', cuerpo: {'email': email}, conSesion: false);

      if (res.statusCode != 200) {
        return {
          'exito': false,
          'detail': ApiService.mensajeDeError(res, 'No se pudo enviar el código. Inténtalo de nuevo.'),
        };
      }

      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      return {
        'exito': true,
        'detail': decoded['detail'] ?? 'Código enviado con éxito.',
      };
    } catch (_) {
      return {'exito': false, 'detail': ApiService.sinConexion};
    }
  }

  static Future<Map<String, dynamic>> restablecerPassword({
    required String email,
    required String codigo,
    required String nuevaPassword,
  }) async {
    try {
      final res = await ApiService.cliente.post('/auth/restablecer-password/', cuerpo: {
        'email': email,
        'codigo': codigo,
        'nueva_password': nuevaPassword,
      }, conSesion: false);
      return ApiService.resultado(res, 200, 'Contraseña actualizada.', 'No se pudo cambiar la contraseña. Inténtalo de nuevo.');
    } catch (_) {
      return {'exito': false, 'detail': ApiService.sinConexion};
    }
  }

  static Future<Map<String, dynamic>?> getMiPerfil() async {
    try {
      final res = await ApiService.cliente.get('/usuarios/mi_perfil/');
      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  static Future<bool> actualizarMiPerfil(Map<String, dynamic> datos) async {
    try {
      final res = await ApiService.cliente.patch('/usuarios/mi_perfil/', cuerpo: datos);
      return res.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  static Future<Map<String, dynamic>> eliminarCuenta(String password) async {
    try {
      final res = await ApiService.cliente.post('/usuarios/eliminar-cuenta/', cuerpo: {'password': password});
      if (res.statusCode == 200) {
        await ApiService.logout();
        return {'exito': true};
      }
      if (res.statusCode == 429) {
        return {'exito': false, 'error': 'Demasiados intentos. Espera un rato e inténtalo de nuevo.'};
      }
      return {'exito': false, 'error': ApiService.mensajeDeError(res, 'No se pudo eliminar la cuenta. Inténtalo de nuevo.')};
    } catch (_) {
      return {'exito': false, 'error': ApiService.sinConexion};
    }
  }
}
