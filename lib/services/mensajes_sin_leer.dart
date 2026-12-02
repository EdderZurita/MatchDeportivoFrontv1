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

/// Convierte `por_actividad` de la misma respuesta en {id del partido: cantidad}.
Map<int, int> parsearSinLeerPartidos(dynamic datos) {
  final resultado = <int, int>{};
  if (datos is! Map) return resultado;
  final porActividad = datos['por_actividad'];
  if (porActividad is! Map) return resultado;
  porActividad.forEach((clave, valor) {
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

  /// Mensajes sin leer del chat de cada partido donde participas.
  static final ValueNotifier<Map<int, int>> porActividad = ValueNotifier<Map<int, int>>({});

  static int get total => porAmigo.value.values.fold(0, (suma, n) => suma + n);

  static int get totalActividades => porActividad.value.values.fold(0, (suma, n) => suma + n);

  static int deActividad(int actividadId) => porActividad.value[actividadId] ?? 0;

  static int de(int amigoId) => porAmigo.value[amigoId] ?? 0;

  /// Consulta al servidor. Si no se puede (sin conexión), deja lo último que se sabía.
  static Future<void> actualizar() async {
    final datos = await ApiService.getMensajesSinLeer();
    if (datos == null) return;
    porAmigo.value = parsearSinLeer(datos);
    porActividad.value = parsearSinLeerPartidos(datos);
  }

  /// Al abrir un chat el servidor marca los mensajes como leídos; esto adelanta el cambio
  /// en pantalla sin esperar la respuesta.
  static void marcarLeidosLocal(int amigoId) {
    if (!porAmigo.value.containsKey(amigoId)) return;
    porAmigo.value = Map<int, int>.of(porAmigo.value)..remove(amigoId);
  }

  /// Igual que [marcarLeidosLocal], para el chat de un partido.
  static void marcarLeidosActividadLocal(int actividadId) {
    if (!porActividad.value.containsKey(actividadId)) return;
    porActividad.value = Map<int, int>.of(porActividad.value)..remove(actividadId);
  }

  static void limpiar() {
    if (porAmigo.value.isNotEmpty) porAmigo.value = {};
    if (porActividad.value.isNotEmpty) porActividad.value = {};
  }
}
