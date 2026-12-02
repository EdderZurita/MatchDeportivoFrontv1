import 'package:flutter_test/flutter_test.dart';
import 'package:matchdeportivo_app/utils/accion_actividad.dart';

AccionActividad _accion({
  bool esOrganizador = false,
  String? miEstado,
  int cupos = 2,
  bool conocido = true,
}) =>
    accionParaActividad(
      esOrganizador: esOrganizador,
      miEstado: miEstado,
      cuposLibres: cupos,
      estadoConocido: conocido,
    );

void main() {
  test('quien organiza gestiona, aunque no haya cupos ni se sepa su estado', () {
    expect(_accion(esOrganizador: true), AccionActividad.gestionar);
    expect(_accion(esOrganizador: true, cupos: 0, conocido: false), AccionActividad.gestionar);
  });

  test('quien ya está confirmado puede salir, incluso con la actividad llena', () {
    expect(_accion(miEstado: 'CONFIRMADA'), AccionActividad.salir);
    expect(_accion(miEstado: 'CONFIRMADA', cupos: 0), AccionActividad.salir);
  });

  test('quien pidió unirse ve que su solicitud está enviada', () {
    expect(_accion(miEstado: 'PENDIENTE'), AccionActividad.pendiente);
  });

  test('quien no participa puede solicitar solo si hay cupos', () {
    expect(_accion(), AccionActividad.unirme);
    expect(_accion(cupos: 0), AccionActividad.ninguna);
  });

  test('mientras se averigua, muestra carga solo si habría algo que ofrecer', () {
    expect(_accion(conocido: false), AccionActividad.cargando);
    expect(_accion(conocido: false, cupos: 0), AccionActividad.ninguna);
  });
}
