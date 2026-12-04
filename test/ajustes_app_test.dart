import 'package:flutter_test/flutter_test.dart';
import 'package:matchdeportivo_app/services/ajustes_app.dart';

void main() {
  group('AjustesApp.escalaValida', () {
    test('acepta cada tamaño ofrecido', () {
      for (final o in AjustesApp.opcionesTamano) {
        expect(AjustesApp.escalaValida(o.escala), o.escala);
      }
    });

    test('un valor desconocido o ausente vuelve a Normal', () {
      expect(AjustesApp.escalaValida(null), 1.0);
      expect(AjustesApp.escalaValida(2.5), 1.0);
      expect(AjustesApp.escalaValida(0.0), 1.0);
    });

    test('ofrece cuatro tamaños y Normal es 1.0', () {
      expect(AjustesApp.opcionesTamano.length, 4);
      expect(AjustesApp.opcionesTamano.firstWhere((o) => o.nombre == 'Normal').escala, 1.0);
    });
  });
}
