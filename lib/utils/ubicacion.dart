import 'dart:async';
import 'package:geolocator/geolocator.dart';

/// Obtiene la posición del teléfono sin quedarse esperando de más.
///
/// Primero usa la última ubicación conocida (instantánea, suficiente para ubicar al usuario en el
/// mapa) y solo si no hay ninguna pide una lectura nueva. Devuelve null si el GPS no respondió a
/// tiempo, para que la pantalla muestre un mensaje claro en vez de una excepción.
Future<Position?> obtenerPosicion({
  Duration espera = const Duration(seconds: 20),
  bool aceptarUltimaConocida = true,
}) async {
  if (aceptarUltimaConocida) {
    try {
      final ultima = await Geolocator.getLastKnownPosition();
      if (ultima != null) return ultima;
    } catch (_) {}
  }
  try {
    return await Geolocator.getCurrentPosition(
      locationSettings: LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: espera),
    );
  } on TimeoutException {
    return null;
  }
}
