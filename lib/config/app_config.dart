/// Configuración central de la app.
///
/// Los valores se pueden cambiar al compilar sin tocar el código:
///   flutter build apk --release \
///     --dart-define=API_BASE_URL=https://TU-BACKEND/api \
///     --dart-define=MAPTILER_KEY=TU_LLAVE
///
/// Sin `--dart-define`, la app usa STAGING (el entorno de pruebas).
class AppConfig {
  AppConfig._();

  /// URL del backend. Por defecto: STAGING.
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://matchdeportivo-back-staging.onrender.com/api',
  );

  /// Llave de MapTiler. Por defecto usa la llave de pruebas (creada el 03-dic-2026, sin restricciones
  /// en el panel hasta después de la presentación); así `flutter run` y `flutter build apk` funcionan
  /// sin `--dart-define`.
  /// Antes de producción: crear una llave nueva, restringirla en el panel
  /// de MapTiler y pasarla con --dart-define=MAPTILER_KEY=...
  static const String mapTilerKey = String.fromEnvironment(
    'MAPTILER_KEY',
    defaultValue: 'BrZ2GiU2Z6jzwXtQGrI3',
  );

  /// Enlace de descarga de la app que se incluye al invitar amigos.
  /// Vacío = el mensaje se envía solo con tu usuario. Cuando la app esté
  /// publicada, cambiar el defaultValue (una línea) o pasar
  /// --dart-define=APP_DOWNLOAD_URL=https://...
  static const String enlaceDescarga = String.fromEnvironment(
    'APP_DOWNLOAD_URL',
    defaultValue: '',
  );

  /// Plantilla de cuadros del mapa (flutter_map).
  static const String mapTilesUrl =
      'https://api.maptiler.com/maps/dataviz/{z}/{x}/{y}.png?key=$mapTilerKey';
}
