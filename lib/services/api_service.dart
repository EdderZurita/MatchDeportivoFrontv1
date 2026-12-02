// ignore_for_file: avoid_print

import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import 'api_client.dart';

class ApiService {
  static const String baseUrl = AppConfig.apiBaseUrl; // por defecto STAGING; ver lib/config/app_config.dart
  static const _storage = FlutterSecureStorage();

  // Cliente HTTP común: cabeceras, token, tiempo máximo y aviso único ante un 401.
  static final ApiClient _api = ApiClient(
    baseUrl: baseUrl,
    obtenerToken: getAccessToken,
    alSesionExpirada: _sesionExpirada,
    renovarSesion: renovarToken,
    // El servidor de pruebas (plan gratis) puede tardar cerca de un minuto en despertar.
    tiempoMaximo: const Duration(seconds: 60),
  );

  /// La pantalla principal lo asigna para llevar a la persona al ingreso cuando la
  /// sesión venció (el servidor respondió 401 estando con sesión).
  static void Function()? alSesionExpirada;

  /// Cliente común, para servicios de la app que viven en otros archivos.
  static ApiClient get cliente => _api;

  /// Pide un access nuevo con el refresh guardado (el servidor entrega también un refresh
  /// nuevo y anula el anterior). `true` = renovado; `false` = el servidor rechazó el
  /// refresh (sesión vencida o cerrada); `null` = no se pudo saber (sin conexión, error).
  static Future<bool?> renovarToken() async {
    try {
      final refresh = await _storage.read(key: 'jwt_refresh');
      if (refresh == null || refresh.isEmpty) return false;
      final res = await _api.post('/auth/token/refresh/', cuerpo: {'refresh': refresh}, conSesion: false);
      if (res.statusCode == 200) {
        final datos = jsonDecode(utf8.decode(res.bodyBytes));
        final access = datos is Map ? datos['access'] : null;
        if (access is! String || access.isEmpty) return null;
        await _storage.write(key: 'jwt_access', value: access);
        final nuevoRefresh = datos['refresh'];
        if (nuevoRefresh is String && nuevoRefresh.isNotEmpty) {
          await _storage.write(key: 'jwt_refresh', value: nuevoRefresh);
        }
        return true;
      }
      if (res.statusCode == 401) return false;
      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> _sesionExpirada() async {
    await logout();
    alSesionExpirada?.call();
  }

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

  /// Cierra la sesión de la persona: avisa al servidor para que anule el refresh de este
  /// teléfono y luego borra los datos locales. Si no hay conexión o el servidor falla, la
  /// sesión se cierra igual en el teléfono (el aviso es de mejor esfuerzo).
  static Future<void> cerrarSesion() async {
    try {
      final refresh = await _storage.read(key: 'jwt_refresh');
      if (refresh != null && refresh.isNotEmpty) {
        await _api.post(
          '/auth/token/blacklist/',
          cuerpo: {'refresh': refresh},
          conSesion: false,
          tiempoMaximo: const Duration(seconds: 5),
        );
      }
    } catch (_) {
      // Sin conexión o servidor sin el endpoint: se cierra la sesión local de todos modos.
    }
    await logout();
  }

  // Último mensaje de error ya redactado para la persona. Lo deja cada llamada que falla
  // (las que devuelven solo verdadero o falso) para que la pantalla lo muestre en vez de
  // un texto genérico.
  static String? ultimoError;

  static const String sesionExpirada = 'Tu sesión expiró. Vuelve a iniciar sesión.';
  static const String sinConexion = 'No hay conexión con el servidor. Revisa tu internet e inténtalo de nuevo.';

  /// Convierte la respuesta de error del servidor en una frase para la persona.
  /// Nunca devuelve textos técnicos: 401, 429 y 5xx usan frases propias.
  static String mensajeDeError(http.Response res, [String porDefecto = 'No se pudo completar la acción. Inténtalo de nuevo.']) {
    if (res.statusCode == 401) return sesionExpirada;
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
      final response = await _api.post('/auth/registro/', cuerpo: datosUsuario, conSesion: false);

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
      final response = await _api.post('/auth/token/', cuerpo: {
        'username': username,
        'password': password,
      }, conSesion: false);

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
      final response = await _api.get('/actividades/');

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
      final response = await _api.get('/actividades/mis-actividades/');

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
      final response = await _api.get('/actividades/mis-inscripciones/');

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
      final response = await _api.post('/actividades/', cuerpo: data);
      return response.statusCode == 201;
    } catch (e) {
      print('Excepción en crearActividad: $e');
      return false;
    }
  }

  static Future<bool> editarActividad(int id, Map<String, dynamic> data) async {
    try {
      final response = await _api.patch('/actividades/$id/', cuerpo: data);
      return response.statusCode == 200;
    } catch (e) {
      print('Excepción en editarActividad: $e');
      return false;
    }
  }

  static Future<bool> eliminarActividad(int id) async {
    try {
      final response = await _api.delete('/actividades/$id/');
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
      final res = await _api.get('/actividades/$actividadId/');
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
      final res = await _api.post('/actividades/$actividadId/inscribirse/');
      return _resultado(res, 201, 'Solicitud enviada.', 'No se pudo enviar la solicitud. Inténtalo de nuevo.');
    } catch (_) {
      return {'exito': false, 'detail': sinConexion};
    }
  }

  // Abandonar partido (RF-11)
  static Future<Map<String, dynamic>> abandonarActividad(int actividadId) async {
    try {
      final res = await _api.post('/actividades/$actividadId/abandonar/');
      return _resultado(res, 200, 'Saliste del partido.', 'No se pudo salir del partido. Inténtalo de nuevo.');
    } catch (_) {
      return {'exito': false, 'detail': sinConexion};
    }
  }

  // Listar los inscritos de un partido
  static Future<List<dynamic>> getParticipantesActividad(int actividadId) async {
    try {
      final res = await _api.get('/inscripciones/?actividad=$actividadId');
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
      final res = await _api.post('/actividades/$actividadId/gestionar_participante/', cuerpo: {
        'usuario_id': usuarioId,
        'estado': nuevoEstado,
      });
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
      final res = await _api.post('/auth/solicitar-recuperacion/', cuerpo: {'email': email}, conSesion: false);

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
      final res = await _api.post('/auth/restablecer-password/', cuerpo: {
        'email': email,
        'codigo': codigo,
        'nueva_password': nuevaPassword,
      }, conSesion: false);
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
      final res = await _api.get('/amistades/mis-amigos/');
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
      final res = await _api.get('/mensajes/sin-leer/');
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
      final res = await _api.get('/usuarios/?search=$query');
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
      final res = await _api.post('/amistades/enviar-solicitud/', cuerpo: {'username': username});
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
      final res = await _api.post('/amistades/eliminar-amigo/', cuerpo: {'amigo_id': amigoId});

      return _resultado(res, 200, 'Amistad eliminada.', 'No se pudo eliminar al amigo. Inténtalo de nuevo.');
    } catch (_) {
      return {'exito': false, 'detail': sinConexion};
    }
  }

  // null = no se pudo consultar; [] = consulta correcta sin resultados.
  static Future<List<dynamic>?> getSolicitudesRecibidasOrNull() async {
    try {
      final res = await _api.get('/amistades/solicitudes-recibidas/');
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
      final res = await _api.post('/amistades/responder-solicitud/', cuerpo: {
        'solicitud_id': solicitudId,
        'accion': accion,
      });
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
      final res = await _api.get('/usuarios/mi_perfil/');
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
      final res = await _api.patch('/usuarios/mi_perfil/', cuerpo: datos);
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
      String queryParam = '';
      if (actividadId != null) {
        queryParam = '?actividad_id=$actividadId';
      } else if (amigoId != null) {
        queryParam = '?amigo_id=$amigoId';
      }

      final res = await _api.get('/mensajes/$queryParam');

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

      final res = await _api.post('/mensajes/', cuerpo: body);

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
      final res = await _api.get('/usuarios/$usuarioId/');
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
      final res = await _api.get('/usuarios/$usuarioId/historial/');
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
      final res = await _api.post('/usuarios/registrar-fcm/', cuerpo: {'token': token});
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
      final res = await _api.get('/calificaciones/pendientes/$actividadId/');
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
      final res = await _api.post('/calificaciones/', cuerpo: {
        'actividad': actividadId,
        'evaluado': evaluadoId,
        'puntuacion': puntuacion,
        'comentario': comentario ?? '',
      });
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
      final body = <String, dynamic>{
        'reportado': reportadoId,
        'motivo': motivo,
        'descripcion': descripcion,
      };
      if (actividadId != null) body['actividad'] = actividadId;

      final res = await _api.post('/reportes/', cuerpo: body);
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
      final res = await _api.post('/bloqueos/', cuerpo: {'bloqueado': usuarioId});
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
      final res = await _api.post('/bloqueos/desbloquear/', cuerpo: {'bloqueado_id': usuarioId});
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
      final res = await _api.post('/pagos/iniciar-suscripcion/');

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
      final res = await _api.get('/pagos/mi-suscripcion/');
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
      final res = await _api.post('/pagos/cancelar-suscripcion/');
      return _resultado(res, 200, 'Suscripción cancelada.', 'No se pudo cancelar la suscripción. Inténtalo de nuevo.');
    } catch (_) {
      return {'exito': false, 'detail': sinConexion};
    }
  }
  static Future<Map<String, dynamic>> crearActividadConDetalle(Map<String, dynamic> datos) async {
    try {
      final res = await _api.post('/actividades/', cuerpo: datos);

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
      final res = await _api.put('/actividades/$id/', cuerpo: datos);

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
      String query = '';
      if (modulo != null && modulo.isNotEmpty) query += 'modulo=$modulo&';
      if (nivel != null && nivel.isNotEmpty) query += 'nivel=$nivel&';

      final res = await _api.get('/admin/logs/?$query');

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
      final res = await _api.post('/usuarios/$usuarioId/cambiar-estado-cuenta/', cuerpo: {'motivo': motivo});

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
      final res = await _api.post('/usuarios/eliminar-cuenta/', cuerpo: {'password': password});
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
      final res = await _api.post('/resenas/', cuerpo: {
        'actividad': actividadId,
        'puntuacion': puntuacion,
        'comentario': comentario,
      });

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
      final res = await _api.get('/resenas/mi-resena/$actividadId/');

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
      final res = await _api.get('/resenas/?actividad=$actividadId');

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
      final res = await _api.get('/actividades/recomendadas/');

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





