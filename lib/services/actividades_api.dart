// ignore_for_file: avoid_print

import 'package:flutter/foundation.dart';
import 'dart:convert';
import 'api_service.dart';

/// Operaciones de partidos: listados, creación, inscripciones, participantes, opiniones y recomendadas.
class ActividadesApi {
  ActividadesApi._();

  // null = no se pudo consultar (error de red o del servidor); [] = consulta correcta sin partidos.
  static Future<List<dynamic>?> getActividadesOrNull() async {
    try {
      final response = await ApiService.cliente.get('/actividades/');

      if (response.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is Map<String, dynamic> && decoded.containsKey('results')) {
          return decoded['results'] as List<dynamic>;
        }
        return decoded as List<dynamic>;
      }
      debugPrint('getActividades: respuesta ${response.statusCode}');
      return null;
    } catch (e) {
      debugPrint('Excepción en getActividades: $e');
      return null;
    }
  }

  static Future<List<dynamic>> getActividades() async {
    return await getActividadesOrNull() ?? [];
  }

  // Obtener únicamente los partidos creados por el usuario logueado
  // null = no se pudo consultar; [] = consulta correcta sin resultados.
  static Future<List<dynamic>?> getMisActividadesOrNull() async {
    try {
      final response = await ApiService.cliente.get('/actividades/mis-actividades/');

      if (response.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is Map<String, dynamic> && decoded.containsKey('results')) {
          return decoded['results'] as List<dynamic>;
        }
        return decoded as List<dynamic>;
      }
      return null;
    } catch (e) {
      debugPrint('Excepción en getMisActividades: $e');
      return null;
    }
  }

  static Future<List<dynamic>> getMisActividades() async => await getMisActividadesOrNull() ?? [];

  // Obtener partidos donde el usuario está inscrito o pendiente de aprobación
  // null = no se pudo consultar; [] = consulta correcta sin resultados.
  static Future<List<dynamic>?> getMisInscripcionesOrNull() async {
    try {
      final response = await ApiService.cliente.get('/actividades/mis-inscripciones/');

      if (response.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is List) return decoded;
        if (decoded is Map && decoded['results'] is List) return decoded['results'];
      }
      return null;
    } catch (e) {
      debugPrint('Excepción en getMisInscripciones: $e');
      return null;
    }
  }

  static Future<List<dynamic>> getMisInscripciones() async => await getMisInscripcionesOrNull() ?? [];

  static Future<bool> crearActividad(Map<String, dynamic> data) async {
    try {
      final response = await ApiService.cliente.post('/actividades/', cuerpo: data);
      return response.statusCode == 201;
    } catch (e) {
      debugPrint('Excepción en crearActividad: $e');
      return false;
    }
  }

  static Future<bool> editarActividad(int id, Map<String, dynamic> data) async {
    try {
      final response = await ApiService.cliente.patch('/actividades/$id/', cuerpo: data);
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('Excepción en editarActividad: $e');
      return false;
    }
  }

  static Future<bool> eliminarActividad(int id) async {
    try {
      final response = await ApiService.cliente.delete('/actividades/$id/');
      return response.statusCode == 204 || response.statusCode == 200;
    } catch (e) {
      debugPrint('Excepción en eliminarActividad: $e');
      return false;
    }
  }

  // Obtener el detalle fresco de una actividad
  static Future<Map<String, dynamic>?> getDetalleActividad(int actividadId) async {
    try {
      final res = await ApiService.cliente.get('/actividades/$actividadId/');
      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes));
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  // Inscribirse al partido (RF-10, RF-12, RF-14)
  static Future<Map<String, dynamic>> inscribirseActividad(int actividadId) async {
    try {
      final res = await ApiService.cliente.post('/actividades/$actividadId/inscribirse/');
      return ApiService.resultado(res, 201, 'Solicitud enviada.', 'No se pudo enviar la solicitud. Inténtalo de nuevo.');
    } catch (_) {
      return {'exito': false, 'detail': ApiService.sinConexion};
    }
  }

  // Abandonar partido (RF-11)
  static Future<Map<String, dynamic>> abandonarActividad(int actividadId) async {
    try {
      final res = await ApiService.cliente.post('/actividades/$actividadId/abandonar/');
      return ApiService.resultado(res, 200, 'Saliste del partido.', 'No se pudo salir del partido. Inténtalo de nuevo.');
    } catch (_) {
      return {'exito': false, 'detail': ApiService.sinConexion};
    }
  }

  // Listar los inscritos de un partido
  static Future<List<dynamic>> getParticipantesActividad(int actividadId) async {
    try {
      final res = await ApiService.cliente.get('/inscripciones/?actividad=$actividadId');
      if (res.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        if (decoded is Map<String, dynamic> && decoded.containsKey('results')) {
          return decoded['results'] as List<dynamic>;
        }
        return decoded as List<dynamic>;
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  // Moderar participante (RF-14: 'CONFIRMADA', 'RECHAZADA', 'EXPULSADA')
  static Future<bool> gestionarParticipante(int actividadId, int usuarioId, String nuevoEstado) async {
    try {
      final res = await ApiService.cliente.post('/actividades/$actividadId/gestionar_participante/', cuerpo: {
        'usuario_id': usuarioId,
        'estado': nuevoEstado,
      });
      if (res.statusCode == 200) {
        ApiService.ultimoError = null;
        return true;
      }
      ApiService.ultimoError = ApiService.mensajeDeError(res, 'No se pudo actualizar al participante. Inténtalo de nuevo.');
      return false;
    } catch (e) {
      ApiService.ultimoError = ApiService.sinConexion;
      return false;
    }
  }

  static Future<Map<String, dynamic>> crearActividadConDetalle(Map<String, dynamic> datos) async {
    try {
      final res = await ApiService.cliente.post('/actividades/', cuerpo: datos);

      final body = res.statusCode < 300 ? jsonDecode(utf8.decode(res.bodyBytes)) : null;
      if (res.statusCode == 201) {
        return {'exito': true, 'data': body};
      } else {
        return {
          'exito': false,
          'codigo': res.statusCode,
          'detail': ApiService.mensajeDeError(res, 'No se pudo crear el partido. Inténtalo de nuevo.'),
        };
      }
    } catch (_) {
      return {'exito': false, 'codigo': 500, 'detail': ApiService.sinConexion};
    }
  }

  static Future<Map<String, dynamic>> editarActividadConDetalle(int id, Map<String, dynamic> datos) async {
    try {
      final res = await ApiService.cliente.put('/actividades/$id/', cuerpo: datos);

      final body = res.statusCode < 300 ? jsonDecode(utf8.decode(res.bodyBytes)) : null;
      if (res.statusCode == 200) {
        return {'exito': true, 'data': body};
      } else {
        return {
          'exito': false,
          'codigo': res.statusCode,
          'detail': ApiService.mensajeDeError(res, 'No se pudo guardar los cambios. Inténtalo de nuevo.'),
        };
      }
    } catch (_) {
      return {'exito': false, 'codigo': 500, 'detail': ApiService.sinConexion};
    }
  }

  static Future<dynamic> crearResenaActividad({
    required int actividadId,
    required int puntuacion,
    required String comentario,
  }) async {
    try {
      final res = await ApiService.cliente.post('/resenas/', cuerpo: {
        'actividad': actividadId,
        'puntuacion': puntuacion,
        'comentario': comentario,
      });

      if (res.statusCode == 201) {
        return {'exito': true, 'data': jsonDecode(utf8.decode(res.bodyBytes))};
      }
      return {'exito': false, 'error': ApiService.mensajeDeError(res, 'No se pudo enviar la reseña. Inténtalo de nuevo.')};
    } catch (_) {
      return {'exito': false, 'error': ApiService.sinConexion};
    }
  }

  static Future<dynamic> getMiResenaActividad(int actividadId) async {
    try {
      final res = await ApiService.cliente.get('/resenas/mi-resena/$actividadId/');

      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes));
      }
      return {'existe': false};
    } catch (_) {
      return {'existe': false};
    }
  }

  static Future<List<dynamic>> getResenasActividad(int actividadId) async {
    try {
      final res = await ApiService.cliente.get('/resenas/?actividad=$actividadId');

      if (res.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        // Soporte para paginación de DRF (results)
        if (decoded is Map<String, dynamic> && decoded.containsKey('results')) {
          return decoded['results'] as List<dynamic>;
        }
        if (decoded is List) return decoded;
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  static Future<dynamic> getActividadesRecomendadas() async {
    try {
      final res = await ApiService.cliente.get('/actividades/recomendadas/');

      if (res.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        List<dynamic> items = [];
        if (decoded is List) items = decoded;
        if (decoded is Map && decoded.containsKey('results')) {
          items = decoded['results'] as List<dynamic>;
        }
        return {'es_premium': true, 'data': items};
      } else if (res.statusCode == 403) {
        return {'es_premium': false, 'data': []};
      }
      return {'es_premium': true, 'data': []};
    } catch (e) {
      debugPrint('Error al obtener partidos recomendados: $e');
      return {'es_premium': true, 'data': []};
    }
  }

  static Future<List<dynamic>> getPendientesCalificar(int actividadId) async {
    try {
      final res = await ApiService.cliente.get('/calificaciones/pendientes/$actividadId/');
      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes)) as List<dynamic>;
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> calificarJugador({
    required int actividadId,
    required int evaluadoId,
    required int puntuacion,
    String? comentario,
  }) async {
    try {
      final res = await ApiService.cliente.post('/calificaciones/', cuerpo: {
        'actividad': actividadId,
        'evaluado': evaluadoId,
        'puntuacion': puntuacion,
        'comentario': comentario ?? '',
      });
      return ApiService.resultado(res, 201, 'Calificación enviada correctamente.', 'No se pudo enviar la calificación. Inténtalo de nuevo.');
    } catch (_) {
      return {'exito': false, 'detail': ApiService.sinConexion};
    }
  }
}
