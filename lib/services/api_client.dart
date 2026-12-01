import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Cliente HTTP común de la app.
///
/// Hace en un solo lugar lo que hoy se repite en cada llamada:
/// - agrega las cabeceras (JSON y, si hay sesión, el token);
/// - aplica un tiempo máximo de espera (por defecto 30 segundos);
/// - si el servidor responde 401 estando con sesión, avisa una sola vez con
///   [alSesionExpirada] para que la app cierre la sesión y lleve al ingreso.
///
/// Los errores de red (sin internet, tiempo agotado) se propagan como excepción;
/// quien llama los convierte en la frase "sin conexión".
class ApiClient {
  ApiClient({
    required this.baseUrl,
    required this.obtenerToken,
    this.alSesionExpirada,
    http.Client? cliente,
    this.tiempoMaximo = const Duration(seconds: 30),
  }) : _cliente = cliente ?? http.Client();

  final String baseUrl;
  final Future<String?> Function() obtenerToken;
  final Future<void> Function()? alSesionExpirada;
  final Duration tiempoMaximo;
  final http.Client _cliente;

  bool _avisandoSesion = false;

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
    final respuesta = await envio.timeout(tiempoMaximo ?? this.tiempoMaximo);

    if (conToken && respuesta.statusCode == 401 && _esSesionExpirada(respuesta)) {
      await _avisarSesionExpirada();
    }
    return respuesta;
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
