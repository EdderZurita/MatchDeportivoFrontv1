import 'package:flutter_test/flutter_test.dart';
import 'package:matchdeportivo_app/utils/deporte_icono.dart';

void main() {
  test('reconoce los deportes con o sin tilde y en mayúsculas', () {
    expect(rutaIconoDeporte('Fútbol'), 'assets/icons/icono_futbol.png');
    expect(rutaIconoDeporte('FUTBOL'), 'assets/icons/icono_futbol.png');
    expect(rutaIconoDeporte('Básquetbol'), 'assets/icons/icono_basquet.png');
    expect(rutaIconoDeporte('Running'), 'assets/icons/icono_running.png');
  });

  test('un deporte desconocido o vacío no tiene ícono', () {
    expect(rutaIconoDeporte('Ajedrez'), '');
    expect(rutaIconoDeporte(null), '');
  });
}
