// ignore_for_file: avoid_print

import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';

class ApiService {
  static const String baseUrl = AppConfig.apiBaseUrl; // por defecto STAGING; ver lib/config/app_config.dart
  static const _storage = FlutterSecureStorage();

  // ==========================================
  // GESTIÓN DE TOKENS Y SESIÓN (RF-2)
  // ==========================================
  static Future<void> saveTokens({
    required String access,
    required String refresh,
    String? username,
  }) async {
    await _storage.write(key: 'jwt_access', value: access);
    await _storage.write(key: 'jwt_refresh', value: refresh);
    if (username != null && username.isNotEmpty) {
      await _storage.write(key: 'username', value: username);
    }
  }

  static Future<String?> getAccessToken() async {
    try {
      return await _storage.read(key: 'jwt_access');
    } catch (e) {
      // Almacenamiento seguro ilegible (p. ej. tras reinstalar la app): se limpia y se
      // sigue como visitante, en vez de romper las pantallas públicas como el mapa.
      print('Almacenamiento seguro ilegible, se reinicia: $e');
      try {
        await _storage.deleteAll();
      } catch (_) {}
      return null;
    }
  }

  static Future<String?> getUsername() async {
    return await _storage.read(key: 'username');
  }

  static Future<void> logout() async {
    await _storage.deleteAll();
  }

  static Future<Map<String, String>> _getHeaders() async {
    final token = await getAccessToken();
    return {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  // Último mensaje de error ya redactado para la persona. Lo deja cada llamada que falla
  // (las que devuelven solo verdadero o falso) para que la pantalla lo muestre en vez de
  // un texto genérico.
  static String? ultimoError;

  static const String sinConexion = 'No hay conexión con el servidor. Revisa tu internet e inténtalo de nuevo.';

  /// Convierte la respuesta de error del servidor en una frase para la persona.
  /// Nunca devuelve textos técnicos: 401, 429 y 5xx usan frases propias.
  static String mensajeDeError(http.Response res, [String porDefecto = 'No se pudo completar la acción. Inténtalo de nuevo.']) {
    if (res.statusCode == 401) return 'Tu sesión expiró. Vuelve a iniciar sesión.';
    if (res.statusCode == 429) return 'Demasiados intentos. Espera un momento e inténtalo de nuevo.';
    if (res.statusCode >= 500) return 'Ocurrió un problema en el servidor. Inténtalo de nuevo en un momento.';
    try {
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      if (data is Map) {
        final detalle = data['detail'];
        if (detalle is String && detalle.trim().isNotEmpty) return detalle;
        for (final valor in data.values) {
          if (valor is List && valor.isNotEmpty && valor.first is String) return valor.first as String;
          if (valor is String && valor.trim().isNotEmpty) return valor;
        }
      }
    } catch (_) {}
    if (res.statusCode == 403) return 'No tienes permiso para hacer esto.';
    if (res.statusCode == 404) return 'No encontramos lo que buscabas.';
    return porDefecto;
  }

  /// Resultado estándar de una acción: si salió bien usa el mensaje del servidor (o uno por
  /// defecto); si salió mal, una frase entendible para la persona (nunca texto técnico).
  static Map<String, dynamic> _resultado(
    http.Response res,
    int codigoExito,
    String exitoPorDefecto,
    String errorPorDefecto,
  ) {
    if (res.statusCode != codigoExito) {
      return {'exito': false, 'detail': mensajeDeError(res, errorPorDefecto)};
    }
    var detail = exitoPorDefecto;
    try {
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      if (data is Map && data['detail'] is String) detail = data['detail'] as String;
    } catch (_) {}
    return {'exito': true, 'detail': detail};
  }

  // ==========================================
  // AUTENTICACIÓN: REGISTRO Y LOGIN (RF-1, RF-2)
  // ==========================================
  static Future<Map<String, dynamic>> registrarUsuario(Map<String, dynamic> datosUsuario) async {
    try {
      final url = Uri.parse('$baseUrl/auth/registro/');
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(datosUsuario),
      );

      final decoded = jsonDecode(response.body);
      if (response.statusCode == 201 || response.statusCode == 200) {
        return {'exito': true, 'data': decoded};
      } else {
        return {'exito': false, 'errores': decoded};
      }
    } catch (_) {
      return {'exito': false, 'errores': {'detail': sinConexion}};
    }
  }

  static Future<bool> login(String username, String password) async {
    try {
      final url = Uri.parse('$baseUrl/auth/token/');
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'username': username,
          'password': password,
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final access = data['access'];
        final refresh = data['refresh'];

        if (access != null && refresh != null) {
          await saveTokens(access: access, refresh: refresh, username: username);
          ultimoError = null;
          return true;
        }
      }
      ultimoError = response.statusCode == 401 || response.statusCode == 400
          ? 'Usuario o contraseña incorrectos.'
          : mensajeDeError(response);
      return false;
    } catch (e) {
      print('Excepción en login: $e');
      ultimoError = sinConexion;
      return false;
    }
  }

  // ==========================================
  // CRUD DE ACTIVIDADES (RF-8, RF-9, RF-13, RF-15)
  // ==========================================
  // null = no se pudo consultar (error de red o del servidor); [] = consulta correcta sin partidos.
  static Future<List<dynamic>?> getActividadesOrNull() async {
    try {
      final headers = await _getHeaders();
      final response = await http
          .get(Uri.parse('$baseUrl/actividades/'), headers: headers)
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is Map<String, dynamic> && decoded.containsKey('results')) {
          return decoded['results'] as List<dynamic>;
        }
        return decoded as List<dynamic>;
      }
      print('getActividades: respuesta ${response.statusCode}');
      return null;
    } catch (e) {
      print('Excepción en getActividades: $e');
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
      final headers = await _getHeaders();
      final response = await http
          .get(Uri.parse('$baseUrl/actividades/mis-actividades/'), headers: headers)
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is Map<String, dynamic> && decoded.containsKey('results')) {
          return decoded['results'] as List<dynamic>;
        }
        return decoded as List<dynamic>;
      }
      return null;
    } catch (e) {
      print('Excepción en getMisActividades: $e');
      return null;
    }
  }

  static Future<List<dynamic>> getMisActividades() async => await getMisActividadesOrNull() ?? [];

  // Obtener partidos donde el usuario está inscrito o pendiente de aprobación
  // null = no se pudo consultar; [] = consulta correcta sin resultados.
  static Future<List<dynamic>?> getMisInscripcionesOrNull() async {
    try {
      final headers = await _getHeaders();
      final response = await http
          .get(Uri.parse('$baseUrl/actividades/mis-inscripciones/'), headers: headers)
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is List) return decoded;
        if (decoded is Map && decoded['results'] is List) return decoded['results'];
      }
      return null;
    } catch (e) {
      print('Excepción en getMisInscripciones: $e');
      return null;
    }
  }

  static Future<List<dynamic>> getMisInscripciones() async => await getMisInscripcionesOrNull() ?? [];

  static Future<bool> crearActividad(Map<String, dynamic> data) async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('$baseUrl/actividades/'),
        headers: headers,
        body: jsonEncode(data),
      );
      return response.statusCode == 201;
    } catch (e) {
      print('Excepción en crearActividad: $e');
      return false;
    }
  }

  static Future<bool> editarActividad(int id, Map<String, dynamic> data) async {
    try {
      final headers = await _getHeaders();
      final response = await http.patch(
        Uri.parse('$baseUrl/actividades/$id/'),
        headers: headers,
        body: jsonEncode(data),
      );
      return response.statusCode == 200;
    } catch (e) {
      print('Excepción en editarActividad: $e');
      return false;
    }
  }

  static Future<bool> eliminarActividad(int id) async {
    try {
      final headers = await _getHeaders();
      final response = await http.delete(
        Uri.parse('$baseUrl/actividades/$id/'),
        headers: headers,
      );
      return response.statusCode == 204 || response.statusCode == 200;
    } catch (e) {
      print('Excepción en eliminarActividad: $e');
      return false;
    }
  }

  // ==========================================
  // FLUJO DE INSCRIPCIONES Y PARTICIPANTES (RF-10, RF-11, RF-12, RF-14)
  // ==========================================

  // Obtener el detalle fresco de una actividad
  static Future<Map<String, dynamic>?> getDetalleActividad(int actividadId) async {
    try {
      final headers = await _getHeaders();
      final res = await http.get(Uri.parse('$baseUrl/actividades/$actividadId/'), headers: headers);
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
      final headers = await _getHeaders();
      final res = await http.post(
        Uri.parse('$baseUrl/actividades/$actividadId/inscribirse/'),
        headers: headers,
      );
      return _resultado(res, 201, 'Solicitud enviada.', 'No se pudo enviar la solicitud. Inténtalo de nuevo.');
    } catch (_) {
      return {'exito': false, 'detail': sinConexion};
    }
  }

  // Abandonar partido (RF-11)
  static Future<Map<String, dynamic>> abandonarActividad(int actividadId) async {
    try {
      final headers = await _getHeaders();
      final res = await http.post(
        Uri.parse('$baseUrl/actividades/$actividadId/abandonar/'),
        headers: headers,
      );
      return _resultado(res, 200, 'Saliste del partido.', 'No se pudo salir del partido. Inténtalo de nuevo.');
    } catch (_) {
      return {'exito': false, 'detail': sinConexion};
    }
  }

  // Listar los inscritos de un partido
  static Future<List<dynamic>> getParticipantesActividad(int actividadId) async {
    try {
      final headers = await _getHeaders();
      final res = await http.get(
        Uri.parse('$baseUrl/inscripciones/?actividad=$actividadId'),
        headers: headers,
      );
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
      final headers = await _getHeaders();
      final res = await http.post(
        Uri.parse('$baseUrl/actividades/$actividadId/gestionar_participante/'),
        headers: headers,
        body: jsonEncode({
          'usuario_id': usuarioId,
          'estado': nuevoEstado,
        }),
      );
      if (res.statusCode == 200) {
        ultimoError = null;
        return true;
      }
      ultimoError = mensajeDeError(res, 'No se pudo actualizar al participante. Inténtalo de nuevo.');
      return false;
    } catch (e) {
      ultimoError = sinConexion;
      return false;
    }
  }

  // ==========================================
  // RECUPERACIÓN DE CONTRASEÑA (CÓDIGO OTP)
  // ==========================================

  static Future<Map<String, dynamic>> solicitarCodigoRecuperacion(String email) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/auth/solicitar-recuperacion/'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email}),
      );

      if (res.statusCode != 200) {
        return {
          'exito': false,
          'detail': mensajeDeError(res, 'No se pudo enviar el código. Inténtalo de nuevo.'),
        };
      }

      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      return {
        'exito': true,
        'detail': decoded['detail'] ?? 'Código enviado con éxito.',
      };
    } catch (_) {
      return {'exito': false, 'detail': sinConexion};
    }
  }

  static Future<Map<String, dynamic>> restablecerPassword({
    required String email,
    required String codigo,
    required String nuevaPassword,
  }) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/auth/restablecer-password/'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email,
          'codigo': codigo,
          'nueva_password': nuevaPassword,
        }),
      );
      return _resultado(res, 200, 'Contraseña actualizada.', 'No se pudo cambiar la contraseña. Inténtalo de nuevo.');
    } catch (_) {
      return {'exito': false, 'detail': sinConexion};
    }
  }

  // ==========================================
  // AMISTADES Y BÚSQUEDA DE USUARIOS
  // ==========================================

  // null = no se pudo consultar; [] = consulta correcta sin resultados.
  static Future<List<dynamic>?> getMisAmigosOrNull() async {
    try {
      final token = await getAccessToken();
      final res = await http.get(
        Uri.parse('$baseUrl/amistades/mis-amigos/'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes));
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  static Future<List<dynamic>> getMisAmigos() async => await getMisAmigosOrNull() ?? [];

  // Mensajes privados sin leer: {total, por_amigo: {id: cantidad}}. null = no se pudo consultar.
  static Future<Map<String, dynamic>?> getMensajesSinLeer() async {
    try {
      final headers = await _getHeaders();
      final res = await http.get(Uri.parse('$baseUrl/mensajes/sin-leer/'), headers: headers);
      if (res.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(utf8.decode(res.bodyBytes)) as Map);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<List<dynamic>> buscarUsuarios(String query) async {
    try {
      final token = await getAccessToken();
      final res = await http.get(
        Uri.parse('$baseUrl/usuarios/?search=$query'),
        headers: {
          'Content-Type': 'application/json',
          if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
      );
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
      final token = await getAccessToken();
      final res = await http.post(
        Uri.parse('$baseUrl/amistades/enviar-solicitud/'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({'username': username}),
      );
      final exito = res.statusCode == 200 || res.statusCode == 201;
      String detail = mensajeDeError(res, 'No se pudo enviar la solicitud. Inténtalo de nuevo.');
      if (exito) {
        try {
          final decoded = jsonDecode(utf8.decode(res.bodyBytes));
          if (decoded is Map && decoded['detail'] is String) detail = decoded['detail'] as String;
        } catch (_) {}
      }
      return {'exito': exito, 'detail': detail};
    } catch (_) {
      return {'exito': false, 'detail': sinConexion};
    }
  }

  static Future<Map<String, dynamic>> eliminarAmigo(int amigoId) async {
    try {
      final token = await getAccessToken();
      final res = await http.post(
        Uri.parse('$baseUrl/amistades/eliminar-amigo/'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({'amigo_id': amigoId}),
      );

      return _resultado(res, 200, 'Amistad eliminada.', 'No se pudo eliminar al amigo. Inténtalo de nuevo.');
    } catch (_) {
      return {'exito': false, 'detail': sinConexion};
    }
  }

  // null = no se pudo consultar; [] = consulta correcta sin resultados.
  static Future<List<dynamic>?> getSolicitudesRecibidasOrNull() async {
    try {
      final token = await getAccessToken();
      final res = await http.get(
        Uri.parse('$baseUrl/amistades/solicitudes-recibidas/'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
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
      final token = await getAccessToken();
      final res = await http.post(
        Uri.parse('$baseUrl/amistades/responder-solicitud/'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          'solicitud_id': solicitudId,
          'accion': accion,
        }),
      );
      return _resultado(res, 200, 'Listo.', 'No se pudo responder la solicitud. Inténtalo de nuevo.');
    } catch (_) {
      return {'exito': false, 'detail': sinConexion};
    }
  }

  // ==========================================
  // PERFIL DE USUARIO (RF-3)
  // ==========================================
  static Future<Map<String, dynamic>?> getMiPerfil() async {
    try {
      final headers = await _getHeaders();
      final res = await http.get(
        Uri.parse('$baseUrl/usuarios/mi_perfil/'),
        headers: headers,
      );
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
      final headers = await _getHeaders();
      final res = await http.patch(
        Uri.parse('$baseUrl/usuarios/mi_perfil/'),
        headers: headers,
        body: jsonEncode(datos),
      );
      return res.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  // ==========================================
  // CHAT Y MENSAJERÍA (1 a 1 Y ACTIVIDADES)
  // ==========================================
  static Future<List<dynamic>> getMensajes({int? actividadId, int? amigoId}) async {
    try {
      final token = await getAccessToken();
      String queryParam = '';
      if (actividadId != null) {
        queryParam = '?actividad_id=$actividadId';
      } else if (amigoId != null) {
        queryParam = '?amigo_id=$amigoId';
      }

      final res = await http.get(
        Uri.parse('$baseUrl/mensajes/$queryParam'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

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
      final token = await getAccessToken();
      final body = <String, dynamic>{
        'contenido': contenido,
      };

      if (actividadId != null) body['actividad'] = actividadId;
      if (amigoId != null) body['receptor'] = amigoId;

      final res = await http.post(
        Uri.parse('$baseUrl/mensajes/'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(body),
      );

      if (res.statusCode == 201 || res.statusCode == 200) {
        ultimoError = null;
        return true;
      }
      ultimoError = mensajeDeError(res, 'No se pudo enviar el mensaje. Inténtalo de nuevo.');
      return false;
    } catch (e) {
      ultimoError = sinConexion;
      return false;
    }
  }

  // ==========================================
  // PERFIL DE AMIGOS E HISTORIAL (RF-7)
  // ==========================================
  static Future<Map<String, dynamic>?> getPerfilUsuario(int usuarioId) async {
    try {
      final headers = await _getHeaders();
      final res = await http.get(
        Uri.parse('$baseUrl/usuarios/$usuarioId/'),
        headers: headers,
      );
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
      final headers = await _getHeaders();
      final res = await http.get(
        Uri.parse('$baseUrl/usuarios/$usuarioId/historial/'),
        headers: headers,
      );
      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes)) as List<dynamic>;
      }
      return [];
    } catch (e) {
      return [];
    }
  }
  static Future<bool> registrarTokenFCM(String token) async {
    try {
      final headers = await _getHeaders();
      final res = await http.post(
        Uri.parse('$baseUrl/usuarios/registrar-fcm/'),
        headers: headers,
        body: jsonEncode({'token': token}),
      );
      return res.statusCode == 200;
    } catch (e) {
      return false;
    }
  }
  // ==========================================
  // RF-18, RF-19: CALIFICACIONES POST-PARTIDO
  // ==========================================
  static Future<List<dynamic>> getPendientesCalificar(int actividadId) async {
    try {
      final headers = await _getHeaders();
      final res = await http.get(
        Uri.parse('$baseUrl/calificaciones/pendientes/$actividadId/'),
        headers: headers,
      );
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
      final headers = await _getHeaders();
      final res = await http.post(
        Uri.parse('$baseUrl/calificaciones/'),
        headers: headers,
        body: jsonEncode({
          'actividad': actividadId,
          'evaluado': evaluadoId,
          'puntuacion': puntuacion,
          'comentario': comentario ?? '',
        }),
      );
      return _resultado(res, 201, 'Calificación enviada correctamente.', 'No se pudo enviar la calificación. Inténtalo de nuevo.');
    } catch (_) {
      return {'exito': false, 'detail': sinConexion};
    }
  }

  // ==========================================
  // RF-20: REPORTE DE USUARIO
  // ==========================================
  static Future<Map<String, dynamic>> reportarUsuario({
    required int reportadoId,
    required String motivo,
    required String descripcion,
    int? actividadId,
  }) async {
    try {
      final headers = await _getHeaders();
      final body = <String, dynamic>{
        'reportado': reportadoId,
        'motivo': motivo,
        'descripcion': descripcion,
      };
      if (actividadId != null) body['actividad'] = actividadId;

      final res = await http.post(
        Uri.parse('$baseUrl/reportes/'),
        headers: headers,
        body: jsonEncode(body),
      );
      return _resultado(res, 201, 'Reporte registrado y enviado a moderación.', 'No se pudo enviar el reporte. Inténtalo de nuevo.');
    } catch (_) {
      return {'exito': false, 'detail': sinConexion};
    }
  }

  // ==========================================
  // RF-21: BLOQUEO DE USUARIO
  // ==========================================
  static Future<bool> bloquearUsuario(int usuarioId) async {
    try {
      final headers = await _getHeaders();
      final res = await http.post(
        Uri.parse('$baseUrl/bloqueos/'),
        headers: headers,
        body: jsonEncode({'bloqueado': usuarioId}),
      );
      if (res.statusCode == 201) {
        ultimoError = null;
        return true;
      }
      ultimoError = mensajeDeError(res, 'No se pudo bloquear a esta persona. Inténtalo de nuevo.');
      return false;
    } catch (e) {
      ultimoError = sinConexion;
      return false;
    }
  }

  static Future<bool> desbloquearUsuario(int usuarioId) async {
    try {
      final headers = await _getHeaders();
      final res = await http.post(
        Uri.parse('$baseUrl/bloqueos/desbloquear/'),
        headers: headers,
        body: jsonEncode({'bloqueado_id': usuarioId}),
      );
      if (res.statusCode == 200) {
        ultimoError = null;
        return true;
      }
      ultimoError = mensajeDeError(res, 'No se pudo desbloquear a esta persona. Inténtalo de nuevo.');
      return false;
    } catch (e) {
      ultimoError = sinConexion;
      return false;
    }
  }
  // ==========================================
  // RF-22, RF-23, RF-24: PASARELA FLOW Y PREMIUM
  // ==========================================

  // RF-22: Solicita la URL y token para vincular tarjeta
  static Future<Map<String, dynamic>> iniciarSuscripcionPremium() async {
    try {
      final headers = await _getHeaders();
      final url = Uri.parse('$baseUrl/pagos/iniciar-suscripcion/');
      final res = await http.post(url, headers: headers);

      if (res.statusCode != 200) {
        return {
          'exito': false,
          'detail': mensajeDeError(res, 'No pudimos iniciar la suscripción. Inténtalo de nuevo.'),
        };
      }

      final data = jsonDecode(utf8.decode(res.bodyBytes));

      return {
        'exito': true,
        'url': data['url'],
        'detail': data['detail'] ?? '',
      };
    } catch (_) {
      return {'exito': false, 'detail': sinConexion};
    }
  }

  // RF-23: Consulta el estado vigente de la suscripción
  static Future<Map<String, dynamic>?> getEstadoSuscripcion() async {
    try {
      final headers = await _getHeaders();
      final res = await http.get(
        Uri.parse('$baseUrl/pagos/mi-suscripcion/'),
        headers: headers,
      );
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
      final headers = await _getHeaders();
      final res = await http.post(
        Uri.parse('$baseUrl/pagos/cancelar-suscripcion/'),
        headers: headers,
      );
      return _resultado(res, 200, 'Suscripción cancelada.', 'No se pudo cancelar la suscripción. Inténtalo de nuevo.');
    } catch (_) {
      return {'exito': false, 'detail': sinConexion};
    }
  }
  static Future<Map<String, dynamic>> crearActividadConDetalle(Map<String, dynamic> datos) async {
    try {
      final headers = await _getHeaders();
      final res = await http.post(
        Uri.parse('$baseUrl/actividades/'),
        headers: headers,
        body: jsonEncode(datos),
      );

      final body = res.statusCode < 300 ? jsonDecode(utf8.decode(res.bodyBytes)) : null;
      if (res.statusCode == 201) {
        return {'exito': true, 'data': body};
      } else {
        return {
          'exito': false,
          'codigo': res.statusCode,
          'detail': mensajeDeError(res, 'No se pudo crear el partido. Inténtalo de nuevo.'),
        };
      }
    } catch (_) {
      return {'exito': false, 'codigo': 500, 'detail': sinConexion};
    }
  }

  static Future<Map<String, dynamic>> editarActividadConDetalle(int id, Map<String, dynamic> datos) async {
    try {
      final headers = await _getHeaders();
      final res = await http.put(
        Uri.parse('$baseUrl/actividades/$id/'),
        headers: headers,
        body: jsonEncode(datos),
      );

      final body = res.statusCode < 300 ? jsonDecode(utf8.decode(res.bodyBytes)) : null;
      if (res.statusCode == 200) {
        return {'exito': true, 'data': body};
      } else {
        return {
          'exito': false,
          'codigo': res.statusCode,
          'detail': mensajeDeError(res, 'No se pudo guardar los cambios. Inténtalo de nuevo.'),
        };
      }
    } catch (_) {
      return {'exito': false, 'codigo': 500, 'detail': sinConexion};
    }
  }

  // ==========================================
  // RF-25: AUDITORÍA Y LOGS DEL SISTEMA
  // ==========================================
  static Future<List<dynamic>> getLogsSistema({String? modulo, String? nivel}) async {
    try {
      final headers = await _getHeaders();
      String query = '';
      if (modulo != null && modulo.isNotEmpty) query += 'modulo=$modulo&';
      if (nivel != null && nivel.isNotEmpty) query += 'nivel=$nivel&';

      final url = Uri.parse('$baseUrl/admin/logs/?$query');
      final res = await http.get(url, headers: headers);

      // Logs de diagnóstico en la consola de Flutter
      print('--> [LOGS HTTP] Status: ${res.statusCode}');
      print('--> [LOGS HTTP] Body: ${res.body}');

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
      print('--> [LOGS ERROR]: $e');
      print(stack);
      return [];
    }
  }

  // ==========================================
  // RF-26: SUSPENSIÓN Y GESTIÓN DE USUARIOS
  // ==========================================
  static Future<dynamic> cambiarEstadoCuenta({
    required int usuarioId,
    required String motivo,
  }) async {
    try {
      final headers = await _getHeaders();
      final url = Uri.parse('$baseUrl/usuarios/$usuarioId/cambiar-estado-cuenta/');

      final res = await http.post(
        url,
        headers: headers,
        body: jsonEncode({'motivo': motivo}),
      );

      if (res.statusCode == 200) {
        return {'exito': true, 'data': jsonDecode(utf8.decode(res.bodyBytes))};
      }
      return {'exito': false, 'error': mensajeDeError(res, 'No se pudo cambiar el estado de la cuenta. Inténtalo de nuevo.')};
    } catch (_) {
      return {'exito': false, 'error': sinConexion};
    }
  }
  // ==========================================
  // ELIMINAR LA PROPIA CUENTA (Google Play / App Store)
  // ==========================================
  static Future<Map<String, dynamic>> eliminarCuenta(String password) async {
    try {
      final headers = await _getHeaders();
      final res = await http
          .post(
            Uri.parse('$baseUrl/usuarios/eliminar-cuenta/'),
            headers: headers,
            body: jsonEncode({'password': password}),
          )
          .timeout(const Duration(seconds: 40));
      if (res.statusCode == 200) {
        await logout();
        return {'exito': true};
      }
      if (res.statusCode == 429) {
        return {'exito': false, 'error': 'Demasiados intentos. Espera un rato e inténtalo de nuevo.'};
      }
      return {'exito': false, 'error': mensajeDeError(res, 'No se pudo eliminar la cuenta. Inténtalo de nuevo.')};
    } catch (_) {
      return {'exito': false, 'error': sinConexion};
    }
  }

  // ==========================================
  // RF-27: RESEÑAS GENERALES DE ACTIVIDAD
  // ==========================================
  static Future<dynamic> crearResenaActividad({
    required int actividadId,
    required int puntuacion,
    required String comentario,
  }) async {
    try {
      final headers = await _getHeaders();
      final url = Uri.parse('$baseUrl/resenas/');

      final res = await http.post(
        url,
        headers: headers,
        body: jsonEncode({
          'actividad': actividadId,
          'puntuacion': puntuacion,
          'comentario': comentario,
        }),
      );

      if (res.statusCode == 201) {
        return {'exito': true, 'data': jsonDecode(utf8.decode(res.bodyBytes))};
      }
      return {'exito': false, 'error': mensajeDeError(res, 'No se pudo enviar la reseña. Inténtalo de nuevo.')};
    } catch (_) {
      return {'exito': false, 'error': sinConexion};
    }
  }

  static Future<dynamic> getMiResenaActividad(int actividadId) async {
    try {
      final headers = await _getHeaders();
      final url = Uri.parse('$baseUrl/resenas/mi-resena/$actividadId/');
      final res = await http.get(url, headers: headers);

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
      final headers = await _getHeaders();
      final url = Uri.parse('$baseUrl/resenas/?actividad=$actividadId');
      final res = await http.get(url, headers: headers);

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
  // ==========================================
  // MOTOR DE MATCHMAKING (PARTIDOS RECOMENDADOS)
  // ==========================================
  static Future<dynamic> getActividadesRecomendadas() async {
    try {
      final headers = await _getHeaders();
      final res = await http.get(
        Uri.parse('$baseUrl/actividades/recomendadas/'),
        headers: headers,
      );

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
      print('Error al obtener partidos recomendados: $e');
      return {'es_premium': true, 'data': []};
    }
  }
}





