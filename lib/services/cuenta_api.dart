import 'dart:convert';
import 'package:http/http.dart' as http;
import 'api_service.dart';

/// Operaciones de la cuenta de quien tiene la sesión abierta.
class CuentaApi {
  CuentaApi._();

  /// Cambia la contraseña. Devuelve `{'exito': bool, 'detail': texto para mostrar}`.
  static Future<Map<String, dynamic>> cambiarPassword({required String actual, required String nueva}) async {
    try {
      final token = await ApiService.getAccessToken();
      final res = await http
          .post(
            Uri.parse('${ApiService.baseUrl}/usuarios/cambiar-password/'),
            headers: {
              'Content-Type': 'application/json',
              if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
            },
            body: jsonEncode({'password_actual': actual, 'password_nueva': nueva}),
          )
          .timeout(const Duration(seconds: 40));
      if (res.statusCode == 200) {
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
