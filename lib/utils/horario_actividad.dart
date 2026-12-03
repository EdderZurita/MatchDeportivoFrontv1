/// Hora de inicio y de término de una actividad, tal como las entrega el Back.
///
/// `fecha_fin` viene vacía en las actividades creadas antes de existir la hora de término;
/// el Back las informa en `fecha_fin_efectiva` (inicio + 2 h).
DateTime? inicioDeActividad(dynamic act) =>
    DateTime.tryParse('${act['fecha_hora'] ?? ''}')?.toLocal();

DateTime? finDeActividad(dynamic act) {
  final fin = DateTime.tryParse('${act['fecha_fin'] ?? act['fecha_fin_efectiva'] ?? ''}')?.toLocal();
  if (fin != null) return fin;
  final inicio = inicioDeActividad(act);
  return inicio?.add(const Duration(hours: 2));
}

String _hhmm(DateTime f) =>
    '${f.hour.toString().padLeft(2, '0')}:${f.minute.toString().padLeft(2, '0')}';

/// "20:00 a 21:30" si el partido tiene hora de término guardada; si no (actividades antiguas, o un
/// Back que aún no la guarda), solo la hora de inicio: no se inventa un término que nadie eligió.
String rangoHoraActividad(dynamic act) {
  final inicio = inicioDeActividad(act);
  if (inicio == null) return '';
  final fin = DateTime.tryParse('${act['fecha_fin'] ?? ''}')?.toLocal();
  return fin == null ? _hhmm(inicio) : '${_hhmm(inicio)} a ${_hhmm(fin)}';
}

/// Si el partido ya terminó (por su hora de término o por su estado).
bool actividadTerminada(dynamic act) {
  final estado = '${act['estado'] ?? ''}';
  if (estado == 'FINALIZADA') return true;
  final fin = finDeActividad(act);
  return fin != null && fin.isBefore(DateTime.now());
}
