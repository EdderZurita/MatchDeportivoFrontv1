import 'dart:convert';
import 'api_service.dart';

/// Mensajes de chat y token de avisos (FCM).
class ChatApi {
  ChatApi._();

  static Future<List<dynamic>> getMensajes({int? actividadId, int? amigoId}) async {
    try {
      String queryParam = '';
      if (actividadId != null) {
        queryParam = '?actividad_id=$actividadId';
      } else if (amigoId != null) {
        queryParam = '?amigo_id=$amigoId';
      }

      final res = await ApiService.cliente.get('/mensajes/$queryParam');

      if (res.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        if (decoded is List) return decoded;
        if (decoded is Map && decoded['results'] is List) return decoded['results'];
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<bool> enviarMensaje({
    int? actividadId,
    int? amigoId,
    required String contenido,
  }) async {
    try {
      final body = <String, dynamic>{
        'contenido': contenido,
      };

      if (actividadId != null) body['actividad'] = actividadId;
      if (amigoId != null) body['receptor'] = amigoId;

      final res = await ApiService.cliente.post('/mensajes/', cuerpo: body);

      if (res.statusCode == 201 || res.statusCode == 200) {
        ApiService.ultimoError = null;
        return true;
      }
      ApiService.ultimoError = ApiService.mensajeDeError(res, 'No se pudo enviar el mensaje. Inténtalo de nuevo.');
      return false;
    } catch (e) {
      ApiService.ultimoError = ApiService.sinConexion;
      return false;
    }
  }

  // Mensajes privados sin leer: {total, por_amigo: {id: cantidad}}. null = no se pudo consultar.
  static Future<Map<String, dynamic>?> getMensajesSinLeer() async {
    try {
      final res = await ApiService.cliente.get('/mensajes/sin-leer/');
      if (res.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(utf8.decode(res.bodyBytes)) as Map);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<bool> registrarTokenFCM(String token) async {
    try {
      final res = await ApiService.cliente.post('/usuarios/registrar-fcm/', cuerpo: {'token': token});
      return res.statusCode == 200;
    } catch (e) {
      return false;
    }
  }
}
