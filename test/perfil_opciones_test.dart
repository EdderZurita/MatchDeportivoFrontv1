import 'package:flutter_test/flutter_test.dart';
import 'package:matchdeportivo_app/utils/perfil_opciones.dart';

void main() {
  group('fechas', () {
    test('fechaParaApi usa el formato AAAA-MM-DD con ceros', () {
      expect(fechaParaApi(DateTime(2001, 3, 7)), '2001-03-07');
    });

    test('fechaLegible usa el formato DD/MM/AAAA', () {
      expect(fechaLegible(DateTime(2001, 3, 7)), '07/03/2001');
    });

    test('fechaDesdeApi lee una fecha y tolera null o texto inválido', () {
      expect(fechaDesdeApi('2001-03-07'), DateTime(2001, 3, 7));
      expect(fechaDesdeApi(null), isNull);
      expect(fechaDesdeApi('no es fecha'), isNull);
    });
  });

  group('edadDe', () {
    final hoy = DateTime(2026, 12, 1);

    test('cumple años hoy: ya tiene la edad nueva', () {
      expect(edadDe(DateTime(2008, 12, 1), hoy), 18);
    });

    test('cumple mañana: todavía tiene la edad anterior', () {
      expect(edadDe(DateTime(2008, 12, 2), hoy), 17);
    });

    test('cumpleaños ya pasado este año', () {
      expect(edadDe(DateTime(1990, 1, 15), hoy), 36);
    });
  });

  test('esMayorDeEdad: alguien nacido hace 30 años es mayor, hace 10 no', () {
    final ahora = DateTime.now();
    expect(esMayorDeEdad(DateTime(ahora.year - 30, 1, 1)), isTrue);
    expect(esMayorDeEdad(DateTime(ahora.year - 10, 1, 1)), isFalse);
  });

  test('edadMinima es 18, igual que el servidor', () {
    expect(edadMinima, 18);
  });
}
