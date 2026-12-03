import 'dart:convert';
import 'api_service.dart';

/// Suscripción premium.
class PagosApi {
  PagosApi._();

  // RF-22: Solicita la URL y token para vincular tarjeta
  static Future<Map<String, dynamic>> iniciarSuscripcionPremium() async {
    try {
      final res = await ApiService.cliente.post('/pagos/iniciar-suscripcion/');

      if (res.statusCode != 200) {
        return {
          'exito': false,
          'detail': ApiService.mensajeDeError(res, 'No pudimos iniciar la suscripción. Inténtalo de nuevo.'),
        };
      }

      final data = jsonDecode(utf8.decode(res.bodyBytes));

      return {
        'exito': true,
        'url': data['url'],
        'detail': data['detail'] ?? '',
      };
    } catch (_) {
      return {'exito': false, 'detail': ApiService.sinConexion};
    }
  }

  // RF-23: Consulta el estado vigente de la suscripción
  static Future<Map<String, dynamic>?> getEstadoSuscripcion() async {
    try {
      final res = await ApiService.cliente.get('/pagos/mi-suscripcion/');
      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  // RF-24: Cancela el cobro recurrente en Flow
  static Future<Map<String, dynamic>> cancelarSuscripcion() async {
    try {
      final res = await ApiService.cliente.post('/pagos/cancelar-suscripcion/');
      return ApiService.resultado(res, 200, 'Suscripción cancelada.', 'No se pudo cancelar la suscripción. Inténtalo de nuevo.');
    } catch (_) {
      return {'exito': false, 'detail': ApiService.sinConexion};
    }
  }
}
