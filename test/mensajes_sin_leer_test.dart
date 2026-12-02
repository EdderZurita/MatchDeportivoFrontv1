import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matchdeportivo_app/services/mensajes_sin_leer.dart';
import 'package:matchdeportivo_app/widgets/insignia_numero.dart';

void main() {
  group('parsearSinLeer', () {
    test('lee las cantidades por amigo', () {
      final r = parsearSinLeer({
        'total': 3,
        'por_amigo': {'12': 2, '15': 1},
      });
      expect(r, {12: 2, 15: 1});
    });

    test('ignora entradas inválidas o en cero', () {
      final r = parsearSinLeer({
        'por_amigo': {'12': 0, 'x': 4, '7': 'tres', '9': 2},
      });
      expect(r, {9: 2});
    });

    test('una respuesta inesperada da vacío', () {
      expect(parsearSinLeer(null), isEmpty);
      expect(parsearSinLeer('hola'), isEmpty);
      expect(parsearSinLeer({'total': 2}), isEmpty);
    });
  });

  group('MensajesSinLeer', () {
    setUp(MensajesSinLeer.limpiar);

    test('suma el total y entrega la cantidad de cada amigo', () {
      MensajesSinLeer.porAmigo.value = {1: 2, 2: 1};
      expect(MensajesSinLeer.total, 3);
      expect(MensajesSinLeer.de(1), 2);
      expect(MensajesSinLeer.de(99), 0);
    });

    test('marcarLeidosLocal quita solo a ese amigo y avisa del cambio', () {
      MensajesSinLeer.porAmigo.value = {1: 2, 2: 1};
      var avisos = 0;
      void oyente() => avisos++;
      MensajesSinLeer.porAmigo.addListener(oyente);
      MensajesSinLeer.marcarLeidosLocal(1);
      MensajesSinLeer.porAmigo.removeListener(oyente);
      expect(MensajesSinLeer.porAmigo.value, {2: 1});
      expect(avisos, 1);
    });

    test('limpiar vacía el contador', () {
      MensajesSinLeer.porAmigo.value = {1: 2};
      MensajesSinLeer.limpiar();
      expect(MensajesSinLeer.total, 0);
    });
  });

  group('chat de partidos', () {
    tearDown(MensajesSinLeer.limpiar);

    test('parsearSinLeerPartidos lee por_actividad y descarta ceros', () {
      final r = parsearSinLeerPartidos({
        'por_actividad': {'12': 3, '7': 0, 'x': 2},
      });
      expect(r, {12: 3});
    });

    test('sin por_actividad devuelve vacío', () {
      expect(parsearSinLeerPartidos({'total': 1}), isEmpty);
      expect(parsearSinLeerPartidos(null), isEmpty);
    });

    test('marcarLeidosActividadLocal quita solo ese partido', () {
      MensajesSinLeer.porActividad.value = {1: 2, 2: 5};
      expect(MensajesSinLeer.totalActividades, 7);
      MensajesSinLeer.marcarLeidosActividadLocal(1);
      expect(MensajesSinLeer.deActividad(1), 0);
      expect(MensajesSinLeer.deActividad(2), 5);
      expect(MensajesSinLeer.totalActividades, 5);
    });
  });

  group('InsigniaNumero', () {
    Future<void> mostrar(WidgetTester t, int n) =>
        t.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: InsigniaNumero(cantidad: n)))));

    testWidgets('muestra el número', (t) async {
      await mostrar(t, 3);
      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('no dibuja nada con cero', (t) async {
      await mostrar(t, 0);
      expect(find.byType(Text), findsNothing);
    });

    testWidgets('pasa de 99 a 99+', (t) async {
      await mostrar(t, 150);
      expect(find.text('99+'), findsOneWidget);
    });
  });
}
