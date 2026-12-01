import 'package:flutter/foundation.dart';
import 'api_service.dart';

/// Convierte la respuesta de `GET /mensajes/sin-leer/` en {id del amigo: cantidad}.
/// Ignora entradas mal formadas y cantidades en cero.
Map<int, int> parsearSinLeer(dynamic datos) {
  final resultado = <int, int>{};
  if (datos is! Map) return resultado;
  final porAmigo = datos['por_amigo'];
  if (porAmigo is! Map) return resultado;
  porAmigo.forEach((clave, valor) {
    final id = int.tryParse('$clave');
    final cantidad = valor is num ? valor.toInt() : int.tryParse('$valor');
    if (id != null && cantidad != null && cantidad > 0) resultado[id] = cantidad;
  });
  return resultado;
}

/// Mensajes privados sin leer, por amigo. Las pantallas escuchan [porAmigo] para
/// mostrar el número en la barra, en la fila Amigos y en cada amigo.
class MensajesSinLeer {
  MensajesSinLeer._();

  static final ValueNotifier<Map<int, int>> porAmigo = ValueNotifier<Map<int, int>>({});

  static int get total => porAmigo.value.values.fold(0, (suma, n) => suma + n);

  static int de(int amigoId) => porAmigo.value[amigoId] ?? 0;

  /// Consulta al servidor. Si no se puede (sin conexión), deja lo último que se sabía.
  static Future<void> actualizar() async {
    final datos = await ApiService.getMensajesSinLeer();
    if (datos == null) return;
    porAmigo.value = parsearSinLeer(datos);
  }

  /// Al abrir un chat el servidor marca los mensajes como leídos; esto adelanta el cambio
  /// en pantalla sin esperar la respuesta.
  static void marcarLeidosLocal(int amigoId) {
    if (!porAmigo.value.containsKey(amigoId)) return;
    porAmigo.value = Map<int, int>.of(porAmigo.value)..remove(amigoId);
  }

  static void limpiar() {
    if (porAmigo.value.isNotEmpty) porAmigo.value = {};
  }
}
