import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Un tamaño de letra que la persona puede elegir en Ajustes.
class OpcionTamanoLetra {
  final String nombre;
  final double escala;
  const OpcionTamanoLetra(this.nombre, this.escala);
}

/// Ajustes de accesibilidad de la app. Hoy: tamaño de letra.
/// Se guardan en el teléfono (almacenamiento seguro, el mismo de la sesión).
class AjustesApp {
  AjustesApp._();

  static const opcionesTamano = <OpcionTamanoLetra>[
    OpcionTamanoLetra('Pequeño', 0.9),
    OpcionTamanoLetra('Normal', 1.0),
    OpcionTamanoLetra('Grande', 1.15),
    OpcionTamanoLetra('Muy grande', 1.3),
  ];

  static const _clave = 'escala_texto';
  static const _almacen = FlutterSecureStorage();

  /// Escala de letra vigente. La app entera escucha este valor.
  static final ValueNotifier<double> escalaTexto = ValueNotifier<double>(1.0);

  /// Devuelve la opción más cercana a [valor]; cualquier valor desconocido es «Normal».
  static double escalaValida(double? valor) {
    if (valor == null) return 1.0;
    for (final o in opcionesTamano) {
      if ((o.escala - valor).abs() < 0.001) return o.escala;
    }
    return 1.0;
  }

  /// Lee la escala guardada. Si falla el almacenamiento, la app sigue con «Normal».
  static Future<void> cargar() async {
    try {
      final texto = await _almacen.read(key: _clave);
      escalaTexto.value = escalaValida(double.tryParse(texto ?? ''));
    } catch (_) {
      escalaTexto.value = 1.0;
    }
  }

  /// Aplica la escala al instante y la guarda para la próxima vez.
  static Future<void> cambiarEscala(double escala) async {
    final valida = escalaValida(escala);
    escalaTexto.value = valida;
    try {
      await _almacen.write(key: _clave, value: valida.toString());
    } catch (_) {
      // Si no se pudo guardar, el cambio vale solo para esta sesión.
    }
  }
}
