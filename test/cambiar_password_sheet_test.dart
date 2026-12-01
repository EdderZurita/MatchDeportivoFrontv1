import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matchdeportivo_app/widgets/cambiar_password_sheet.dart';

void main() {
  Future<List<Map<String, String>>> abrir(
    WidgetTester t, {
    Map<String, dynamic> respuesta = const {'exito': true, 'detail': 'ok'},
    List<bool?>? resultado,
  }) async {
    t.view.physicalSize = const Size(800, 1600);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    final llamadas = <Map<String, String>>[];
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  final r = await mostrarCambiarPassword(
                    context,
                    enviar: ({required String actual, required String nueva}) async {
                      llamadas.add({'actual': actual, 'nueva': nueva});
                      return respuesta;
                    },
                  );
                  resultado?.add(r);
                },
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('abrir'));
    await t.pumpAndSettle();
    return llamadas;
  }

  Future<void> escribir(WidgetTester t, String actual, String nueva, String repetir) async {
    await t.enterText(find.widgetWithText(TextField, 'Contraseña actual'), actual);
    await t.enterText(find.widgetWithText(TextField, 'Nueva contraseña'), nueva);
    await t.enterText(find.widgetWithText(TextField, 'Repite la nueva contraseña'), repetir);
  }

  testWidgets('el botón Cancelar es legible (no queda aplastado)', (t) async {
    await abrir(t);
    final ancho = t.getSize(find.widgetWithText(OutlinedButton, 'Cancelar')).width;
    expect(ancho, greaterThan(100));
  });

  testWidgets('si las nuevas no coinciden avisa y no llama al servidor', (t) async {
    final llamadas = await abrir(t);
    await escribir(t, 'ClaveVieja123', 'ClaveNueva-456x', 'otra-distinta');
    await t.tap(find.text('Guardar contraseña'));
    await t.pumpAndSettle();
    expect(find.text('Las contraseñas nuevas no coinciden.'), findsOneWidget);
    expect(llamadas, isEmpty);
  });

  testWidgets('una nueva muy corta o igual a la actual no se envía', (t) async {
    final llamadas = await abrir(t);
    await escribir(t, 'ClaveVieja123', 'corta', 'corta');
    await t.tap(find.text('Guardar contraseña'));
    await t.pumpAndSettle();
    expect(find.text('La nueva contraseña debe tener al menos 8 caracteres.'), findsOneWidget);

    await escribir(t, 'ClaveVieja123', 'ClaveVieja123', 'ClaveVieja123');
    await t.tap(find.text('Guardar contraseña'));
    await t.pumpAndSettle();
    expect(find.text('La nueva contraseña debe ser distinta de la actual.'), findsOneWidget);
    expect(llamadas, isEmpty);
  });

  testWidgets('con datos válidos envía y se cierra devolviendo true', (t) async {
    final resultado = <bool?>[];
    final llamadas = await abrir(t, resultado: resultado);
    await escribir(t, 'ClaveVieja123', 'ClaveNueva-456x', 'ClaveNueva-456x');
    await t.tap(find.text('Guardar contraseña'));
    await t.pumpAndSettle();
    expect(llamadas, [
      {'actual': 'ClaveVieja123', 'nueva': 'ClaveNueva-456x'},
    ]);
    expect(resultado, [true]);
    expect(find.text('Cambiar contraseña'), findsNothing);
  });

  testWidgets('si el servidor rechaza, muestra su mensaje y sigue abierto', (t) async {
    await abrir(t, respuesta: {'exito': false, 'detail': 'La contraseña actual no es correcta.'});
    await escribir(t, 'mala', 'ClaveNueva-456x', 'ClaveNueva-456x');
    await t.tap(find.text('Guardar contraseña'));
    await t.pumpAndSettle();
    expect(find.text('La contraseña actual no es correcta.'), findsOneWidget);
    expect(find.text('Cambiar contraseña'), findsOneWidget);
  });
}
