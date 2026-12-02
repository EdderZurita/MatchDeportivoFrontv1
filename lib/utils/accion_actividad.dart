/// Qué botón principal ofrece la ficha de una actividad según el vínculo de la persona.
enum AccionActividad {
  /// Aún se está averiguando si la persona participa.
  cargando,

  /// Es quien la organiza.
  gestionar,

  /// Ya está confirmada: puede salir.
  salir,

  /// Pidió unirse y espera la respuesta del organizador.
  pendiente,

  /// Aún no participa y hay cupos.
  unirme,

  /// No hay nada que ofrecer (sin cupos y sin vínculo).
  ninguna,
}

/// Decide el botón principal. [miEstado] es el estado de mi inscripción
/// (`CONFIRMADA`, `PENDIENTE`) o `null` si no participo.
AccionActividad accionParaActividad({
  required bool esOrganizador,
  required String? miEstado,
  required int cuposLibres,
  required bool estadoConocido,
}) {
  if (esOrganizador) return AccionActividad.gestionar;
  if (!estadoConocido) return cuposLibres > 0 ? AccionActividad.cargando : AccionActividad.ninguna;
  if (miEstado == 'CONFIRMADA') return AccionActividad.salir;
  if (miEstado == 'PENDIENTE') return AccionActividad.pendiente;
  return cuposLibres > 0 ? AccionActividad.unirme : AccionActividad.ninguna;
}
