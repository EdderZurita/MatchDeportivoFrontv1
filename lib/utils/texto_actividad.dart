/// Cómo llamar a una actividad según su deporte: una carrera no es un "partido".
///
/// Fútbol, básquetbol, pádel, tenis y vóleibol son partidos; el running es una carrera;
/// cualquier otro deporte (u "Otro") se llama simplemente actividad.
class TextoActividad {
  const TextoActividad(this.nombre, {this.femenino = false});

  /// En minúscula: "partido", "carrera", "actividad".
  final String nombre;
  final bool femenino;

  String get nombreMayus => '${nombre[0].toUpperCase()}${nombre.substring(1)}';
  String get el => femenino ? 'la' : 'el';
  String get del => femenino ? 'de la' : 'del';
  String get al => femenino ? 'a la' : 'al';
  String get este => femenino ? 'esta' : 'este';
  String get esteMayus => femenino ? 'Esta' : 'Este';
  String get terminado => femenino ? 'terminada' : 'terminado';
  String get concluido => femenino ? 'concluida' : 'concluido';
  String get lleno => femenino ? 'llena' : 'lleno';
}

const TextoActividad _partido = TextoActividad('partido');
const TextoActividad _carrera = TextoActividad('carrera', femenino: true);
const TextoActividad _actividad = TextoActividad('actividad', femenino: true);

/// Elige la palabra según el deporte tal como lo muestra la app ("Fútbol / Pichanga",
/// "Running"...) o como lo guarda el servidor ("FUTBOL", "RUNNING"...).
TextoActividad textoDeActividad(String? deporte) {
  final dep = (deporte ?? '').toLowerCase().trim();
  if (dep.contains('running') || dep.contains('correr') || dep.contains('trote') || dep.contains('carrera')) {
    return _carrera;
  }
  const deDePartido = [
    'fútbol', 'futbol', 'soccer', 'básquet', 'basquet', 'basket', 'tenis', 'tennis',
    'pádel', 'padel', 'voleibol', 'voley', 'vóley', 'volleyball',
  ];
  if (deDePartido.any(dep.contains)) return _partido;
  return _actividad;
}
