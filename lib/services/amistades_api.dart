import 'dart:convert';
import 'api_service.dart';

/// Amistades, perfiles de otras personas, reportes y bloqueos.
class AmistadesApi {
  AmistadesApi._();

  // null = no se pudo consultar; [] = consulta correcta sin resultados.
  static Future<List<dynamic>?> getMisAmigosOrNull() async {
    try {
      final res = await ApiService.cliente.get('/amistades/mis-amigos/');
      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes));
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  // Todas mis relaciones (amigos y solicitudes pendientes). null = no se pudo consultar.
  static Future<List<dynamic>?> getRelacionesOrNull() async {
    try {
      final res = await ApiService.cliente.get('/amistades/');
      if (res.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        if (decoded is List) return decoded;
        if (decoded is Map && decoded['results'] is List) return decoded['results'];
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  static Future<List<dynamic>> getMisAmigos() async => await getMisAmigosOrNull() ?? [];

  static Future<List<dynamic>> buscarUsuarios(String query) async {
    try {
      final res = await ApiService.cliente.get('/usuarios/?search=$query');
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

  static Future<Map<String, dynamic>> enviarSolicitudAmistad(String username) async {
    try {
      final res = await ApiService.cliente.post('/amistades/enviar-solicitud/', cuerpo: {'username': username});
      final exito = res.statusCode == 200 || res.statusCode == 201;
      String detail = ApiService.mensajeDeError(res, 'No se pudo enviar la solicitud. Inténtalo de nuevo.');
      String? codigo;
      try {
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        if (decoded is Map) {
          if (decoded['code'] is String) codigo = decoded['code'] as String;
          if (exito && decoded['detail'] is String) detail = decoded['detail'] as String;
        }
      } catch (_) {}
      // `codigo` = 'limite_amigos' cuando la cuenta gratuita ya tiene 5 amigos.
      return {'exito': exito, 'detail': detail, 'codigo': codigo};
    } catch (_) {
      return {'exito': false, 'detail': ApiService.sinConexion};
    }
  }

  static Future<Map<String, dynamic>> eliminarAmigo(int amigoId) async {
    try {
      final res = await ApiService.cliente.post('/amistades/eliminar-amigo/', cuerpo: {'amigo_id': amigoId});

      return ApiService.resultado(res, 200, 'Amistad eliminada.', 'No se pudo eliminar al amigo. Inténtalo de nuevo.');
    } catch (_) {
      return {'exito': false, 'detail': ApiService.sinConexion};
    }
  }

  // null = no se pudo consultar; [] = consulta correcta sin resultados.
  static Future<List<dynamic>?> getSolicitudesRecibidasOrNull() async {
    try {
      final res = await ApiService.cliente.get('/amistades/solicitudes-recibidas/');
      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes));
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  static Future<List<dynamic>> getSolicitudesRecibidas() async => await getSolicitudesRecibidasOrNull() ?? [];

  static Future<Map<String, dynamic>> responderSolicitud(int solicitudId, String accion) async {
    try {
      final res = await ApiService.cliente.post('/amistades/responder-solicitud/', cuerpo: {
        'solicitud_id': solicitudId,
        'accion': accion,
      });
      return ApiService.resultado(res, 200, 'Listo.', 'No se pudo responder la solicitud. Inténtalo de nuevo.');
    } catch (_) {
      return {'exito': false, 'detail': ApiService.sinConexion};
    }
  }

  static Future<Map<String, dynamic>?> getPerfilUsuario(int usuarioId) async {
    try {
      final res = await ApiService.cliente.get('/usuarios/$usuarioId/');
      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  static Future<List<dynamic>> getHistorialUsuario(int usuarioId) async {
    try {
      final res = await ApiService.cliente.get('/usuarios/$usuarioId/historial/');
      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes)) as List<dynamic>;
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> reportarUsuario({
    required int reportadoId,
    required String motivo,
    required String descripcion,
    int? actividadId,
  }) async {
    try {
      final body = <String, dynamic>{
        'reportado': reportadoId,
        'motivo': motivo,
        'descripcion': descripcion,
      };
      if (actividadId != null) body['actividad'] = actividadId;

      final res = await ApiService.cliente.post('/reportes/', cuerpo: body);
      return ApiService.resultado(res, 201, 'Reporte registrado y enviado a moderación.', 'No se pudo enviar el reporte. Inténtalo de nuevo.');
    } catch (_) {
      return {'exito': false, 'detail': ApiService.sinConexion};
    }
  }

  static Future<bool> bloquearUsuario(int usuarioId) async {
    try {
      final res = await ApiService.cliente.post('/bloqueos/', cuerpo: {'bloqueado': usuarioId});
      if (res.statusCode == 201) {
        ApiService.ultimoError = null;
        return true;
      }
      ApiService.ultimoError = ApiService.mensajeDeError(res, 'No se pudo bloquear a esta persona. Inténtalo de nuevo.');
      return false;
    } catch (e) {
      ApiService.ultimoError = ApiService.sinConexion;
      return false;
    }
  }

  static Future<bool> desbloquearUsuario(int usuarioId) async {
    try {
      final res = await ApiService.cliente.post('/bloqueos/desbloquear/', cuerpo: {'bloqueado_id': usuarioId});
      if (res.statusCode == 200) {
        ApiService.ultimoError = null;
        return true;
      }
      ApiService.ultimoError = ApiService.mensajeDeError(res, 'No se pudo desbloquear a esta persona. Inténtalo de nuevo.');
      return false;
    } catch (e) {
      ApiService.ultimoError = ApiService.sinConexion;
      return false;
    }
  }
}
