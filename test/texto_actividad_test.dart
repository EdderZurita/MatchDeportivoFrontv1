import 'package:flutter_test/flutter_test.dart';
import 'package:matchdeportivo_app/utils/texto_actividad.dart';

void main() {
  test('los deportes de equipo y de raqueta son partidos', () {
    for (final dep in ['Fútbol / Pichanga', 'FUTBOL', 'Básquetbol', 'BASKETBOL', 'Pádel', 'Tenis', 'Voleibol']) {
      expect(textoDeActividad(dep).nombre, 'partido', reason: dep);
    }
  });

  test('el running es una carrera, en femenino', () {
    for (final dep in ['Running', 'RUNNING']) {
      final t = textoDeActividad(dep);
      expect(t.nombre, 'carrera');
      expect(t.nombreMayus, 'Carrera');
      expect(t.del, 'de la');
      expect(t.al, 'a la');
      expect(t.este, 'esta');
      expect(t.terminado, 'terminada');
    }
  });

  test('otro deporte, desconocido o vacío se llama actividad', () {
    for (final dep in ['Otro', 'OTRO', '', null, 'Yoga']) {
      expect(textoDeActividad(dep).nombre, 'actividad', reason: '$dep');
    }
  });

  test('el partido va en masculino', () {
    final t = textoDeActividad('Fútbol');
    expect('Salir ${t.del} ${t.nombre}', 'Salir del partido');
    expect('Solicitar unirme ${t.al} ${t.nombre}', 'Solicitar unirme al partido');
    expect('${t.nombreMayus} ${t.terminado}', 'Partido terminado');
  });
}
