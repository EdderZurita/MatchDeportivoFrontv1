// ignore_for_file: avoid_print

import 'package:flutter/foundation.dart';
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
      debugPrint('Almacenamiento seguro ilegible, se reinicia: $e');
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
  static Map<String, dynamic> resultado(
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
      debugPrint('Excepción en login: $e');
      ultimoError = sinConexion;
      return false;
    }
  }

}

