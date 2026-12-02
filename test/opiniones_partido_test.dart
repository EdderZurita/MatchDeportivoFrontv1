import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matchdeportivo_app/widgets/opiniones_partido.dart';

Map<String, dynamic> _resena(String quien, int puntos, String texto) => {
      'usuario_nombre': quien,
      'puntuacion': puntos,
      'comentario': texto,
      'creado_en': '2026-11-29T10:00:00Z',
    };

Future<void> _montar(
  WidgetTester tester, {
  required List<dynamic> resenas,
  int? total,
  double? promedio,
}) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: OpinionesPartido(
          actividadId: 7,
          total: total,
          promedio: promedio,
          cargar: (_) async => resenas,
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('sin opiniones avisa que todavía no hay', (tester) async {
    await _montar(tester, resenas: [], total: 0);

    expect(find.text('Todavía no hay opiniones de este partido.'), findsOneWidget);
  });

  testWidgets('muestra el promedio del servidor con coma, la cantidad y las 3 primeras', (tester) async {
    await _montar(
      tester,
      total: 5,
      promedio: 4.3,
      resenas: [
        _resena('camila', 5, 'Muy bien'),
        _resena('diego', 4, 'Parejo'),
        _resena('joaquin', 4, 'Sin peleas'),
        _resena('marcela', 4, 'Cuarta'),
        _resena('ignacio', 5, 'Quinta'),
      ],
    );

    expect(find.text('4,3'), findsOneWidget);
    expect(find.text('5 opiniones de este partido'), findsOneWidget);
    expect(find.text('Muy bien'), findsOneWidget);
    expect(find.text('Sin peleas'), findsOneWidget);
    expect(find.text('Cuarta'), findsNothing);
    expect(find.text('Ver las 5 opiniones'), findsOneWidget);
  });

  testWidgets('"Ver las N opiniones" muestra todas y luego "Ver menos" vuelve a 3', (tester) async {
    await _montar(
      tester,
      total: 4,
      promedio: 4.0,
      resenas: [
        _resena('a', 4, 'Uno'),
        _resena('b', 4, 'Dos'),
        _resena('c', 4, 'Tres'),
        _resena('d', 4, 'Cuatro'),
      ],
    );

    await tester.tap(find.text('Ver las 4 opiniones'));
    await tester.pumpAndSettle();
    expect(find.text('Cuatro'), findsOneWidget);

    await tester.tap(find.text('Ver menos'));
    await tester.pumpAndSettle();
    expect(find.text('Cuatro'), findsNothing);
  });

  testWidgets('con pocas opiniones no ofrece "Ver las N"', (tester) async {
    await _montar(tester, total: 1, promedio: 5.0, resenas: [_resena('a', 5, 'Genial')]);

    expect(find.text('1 opinión de este partido'), findsOneWidget);
    expect(find.textContaining('Ver las'), findsNothing);
  });

  testWidgets('si el servidor aún no entrega los números, los calcula con las reseñas', (tester) async {
    await _montar(tester, resenas: [_resena('a', 5, 'Uno'), _resena('b', 4, 'Dos')]);

    expect(find.text('4,5'), findsOneWidget);
    expect(find.text('2 opiniones de este partido'), findsOneWidget);
  });

  testWidgets('el promedio se anuncia completo a quien usa lector de pantalla', (tester) async {
    final semantica = tester.ensureSemantics();
    await _montar(tester, total: 2, promedio: 4.5, resenas: [_resena('a', 5, 'Uno'), _resena('b', 4, 'Dos')]);

    expect(find.bySemanticsLabel('Promedio 4,5 de 5, 2 opiniones'), findsOneWidget);
    semantica.dispose();
  });
}
