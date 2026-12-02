import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Cliente HTTP común de la app.
///
/// Hace en un solo lugar lo que hoy se repite en cada llamada:
/// - agrega las cabeceras (JSON y, si hay sesión, el token);
/// - aplica un tiempo máximo de espera (por defecto 30 segundos);
/// - si el servidor responde 401 por sesión vencida, primero intenta renovar el token
///   con [renovarSesion] (una sola renovación compartida entre todas las llamadas que
///   fallen a la vez) y repite la llamada una vez; solo si el servidor rechaza la
///   renovación avisa una sola vez con [alSesionExpirada] para ir al ingreso.
///
/// Los errores de red (sin internet, tiempo agotado) se propagan como excepción;
/// quien llama los convierte en la frase "sin conexión".
class ApiClient {
  ApiClient({
    required this.baseUrl,
    required this.obtenerToken,
    this.alSesionExpirada,
    this.renovarSesion,
    http.Client? cliente,
    this.tiempoMaximo = const Duration(seconds: 30),
  }) : _cliente = cliente ?? http.Client();

  final String baseUrl;
  final Future<String?> Function() obtenerToken;
  final Future<void> Function()? alSesionExpirada;

  /// Renueva el token. Devuelve `true` si quedó renovado, `false` si el servidor rechazó
  /// la renovación (sesión realmente vencida) y `null` si no se pudo saber (sin conexión
  /// o error del servidor): en ese caso la sesión se conserva.
  final Future<bool?> Function()? renovarSesion;
  final Duration tiempoMaximo;
  final http.Client _cliente;

  bool _avisandoSesion = false;
  Future<bool?>? _renovando;

  Future<http.Response> get(String ruta, {bool conSesion = true, Duration? tiempoMaximo}) =>
      _enviar('GET', ruta, conSesion: conSesion, tiempoMaximo: tiempoMaximo);

  Future<http.Response> post(String ruta, {Object? cuerpo, bool conSesion = true, Duration? tiempoMaximo}) =>
      _enviar('POST', ruta, cuerpo: cuerpo, conSesion: conSesion, tiempoMaximo: tiempoMaximo);

  Future<http.Response> put(String ruta, {Object? cuerpo, bool conSesion = true, Duration? tiempoMaximo}) =>
      _enviar('PUT', ruta, cuerpo: cuerpo, conSesion: conSesion, tiempoMaximo: tiempoMaximo);

  Future<http.Response> patch(String ruta, {Object? cuerpo, bool conSesion = true, Duration? tiempoMaximo}) =>
      _enviar('PATCH', ruta, cuerpo: cuerpo, conSesion: conSesion, tiempoMaximo: tiempoMaximo);

  Future<http.Response> delete(String ruta, {bool conSesion = true, Duration? tiempoMaximo}) =>
      _enviar('DELETE', ruta, conSesion: conSesion, tiempoMaximo: tiempoMaximo);

  Future<http.Response> _enviar(
    String metodo,
    String ruta, {
    Object? cuerpo,
    required bool conSesion,
    Duration? tiempoMaximo,
  }) async {
    final token = conSesion ? await obtenerToken() : null;
    final respuesta = await _enviarUna(metodo, ruta, token, cuerpo, tiempoMaximo);
    final conToken = token != null && token.isNotEmpty;
    if (!conToken || respuesta.statusCode != 401 || !_esSesionExpirada(respuesta)) {
      return respuesta;
    }

    final renovar = renovarSesion;
    if (renovar != null) {
      // Si otra llamada ya renovó mientras esta viajaba, basta con repetir con el token nuevo.
      final actual = await obtenerToken();
      bool? renovado;
      if (actual != null && actual.isNotEmpty && actual != token) {
        renovado = true;
      } else {
        renovado = await (_renovando ??= renovar().whenComplete(() => _renovando = null));
      }
      if (renovado == null) return respuesta;
      if (renovado) {
        final nuevo = await obtenerToken();
        return _enviarUna(metodo, ruta, nuevo, cuerpo, tiempoMaximo);
      }
    }
    await _avisarSesionExpirada();
    return respuesta;
  }

  Future<http.Response> _enviarUna(
    String metodo,
    String ruta,
    String? token,
    Object? cuerpo,
    Duration? tiempoMaximo,
  ) async {
    final conToken = token != null && token.isNotEmpty;
    final cabeceras = <String, String>{
      'Content-Type': 'application/json',
      if (conToken) 'Authorization': 'Bearer $token',
    };
    final uri = Uri.parse('$baseUrl$ruta');
    final String? texto = cuerpo == null ? null : jsonEncode(cuerpo);

    final Future<http.Response> envio = switch (metodo) {
      'POST' => _cliente.post(uri, headers: cabeceras, body: texto),
      'PUT' => _cliente.put(uri, headers: cabeceras, body: texto),
      'PATCH' => _cliente.patch(uri, headers: cabeceras, body: texto),
      'DELETE' => _cliente.delete(uri, headers: cabeceras),
      _ => _cliente.get(uri, headers: cabeceras),
    };
    return envio.timeout(tiempoMaximo ?? this.tiempoMaximo);
  }

  /// El servidor nuevo distingue el 401 por vencimiento de sesión (código `sesion_expirada`)
  /// de otros motivos, como credenciales incorrectas: solo el primero cierra la sesión.
  /// Si la respuesta no trae código (servidor antiguo), se trata como sesión vencida.
  static bool _esSesionExpirada(http.Response respuesta) {
    try {
      final datos = jsonDecode(utf8.decode(respuesta.bodyBytes));
      if (datos is Map && datos['code'] != null) return datos['code'] == 'sesion_expirada';
    } catch (_) {}
    return true;
  }

  Future<void> _avisarSesionExpirada() async {
    final aviso = alSesionExpirada;
    if (aviso == null || _avisandoSesion) return;
    _avisandoSesion = true;
    try {
      await aviso();
    } finally {
      _avisandoSesion = false;
    }
  }
}
