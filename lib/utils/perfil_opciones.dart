import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Edad mínima para usar la app (la misma que valida el servidor).
const int edadMinima = 18;

const Map<String, String> generos = {
  'HOMBRE': 'Hombre',
  'MUJER': 'Mujer',
  'OTRO': 'Otro',
  'NO_DECIR': 'Prefiero no decir',
};

/// Dato sensible: siempre opcional y privado salvo que la persona lo muestre.
const Map<String, String> orientaciones = {
  'HETERO': 'Heterosexual',
  'GAY': 'Gay',
  'LESBIANA': 'Lesbiana',
  'BI': 'Bisexual',
  'OTRA': 'Otra',
  'NO_DECIR': 'Prefiero no decir',
};

DateTime? fechaDesdeApi(dynamic valor) {
  if (valor == null) return null;
  return DateTime.tryParse(valor.toString());
}

String fechaParaApi(DateTime f) =>
    '${f.year.toString().padLeft(4, '0')}-${f.month.toString().padLeft(2, '0')}-${f.day.toString().padLeft(2, '0')}';

String fechaLegible(DateTime f) =>
    '${f.day.toString().padLeft(2, '0')}/${f.month.toString().padLeft(2, '0')}/${f.year}';

int edadDe(DateTime nacimiento, [DateTime? hoy]) {
  final h = hoy ?? DateTime.now();
  var edad = h.year - nacimiento.year;
  if (h.month < nacimiento.month || (h.month == nacimiento.month && h.day < nacimiento.day)) {
    edad--;
  }
  return edad;
}

bool esMayorDeEdad(DateTime nacimiento) => edadDe(nacimiento) >= edadMinima;

/// Campo que abre un selector de fecha. No guarda estado propio: el valor y el
/// error los maneja la pantalla, así sirve tanto en el registro como al editar.
class CampoFechaNacimiento extends StatelessWidget {
  final DateTime? valor;
  final ValueChanged<DateTime> onElegida;
  final InputDecoration decoracion;
  final String? error;

  const CampoFechaNacimiento({
    super.key,
    required this.valor,
    required this.onElegida,
    required this.decoracion,
    this.error,
  });

  Future<void> _elegir(BuildContext context) async {
    final hoy = DateTime.now();
    final ultima = DateTime(hoy.year - edadMinima, hoy.month, hoy.day);
    final primera = DateTime(hoy.year - 100, 1, 1);
    var inicial = valor ?? DateTime(hoy.year - 25, hoy.month, hoy.day);
    if (inicial.isAfter(ultima)) inicial = ultima;
    final elegida = await showDatePicker(
      context: context,
      initialDate: inicial,
      firstDate: primera,
      lastDate: ultima,
      helpText: 'Fecha de nacimiento',
      initialEntryMode: DatePickerEntryMode.calendarOnly,
    );
    if (elegida != null) onElegida(elegida);
  }

  @override
  Widget build(BuildContext context) {
    final conEtiqueta = decoracion.labelText != null;
    final hayValor = valor != null;
    return Semantics(
      button: true,
      label: 'Fecha de nacimiento',
      value: hayValor ? fechaLegible(valor!) : 'sin elegir',
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _elegir(context),
        child: InputDecorator(
          decoration: decoracion.copyWith(
            errorText: error,
            suffixIcon: const Icon(Icons.calendar_month_outlined, color: AppColors.primary),
          ),
          isEmpty: !hayValor && conEtiqueta,
          child: Text(
            hayValor
                ? fechaLegible(valor!)
                : (conEtiqueta ? '' : (decoracion.hintText ?? '')),
            style: TextStyle(
              fontSize: 16,
              color: hayValor ? AppColors.ink : AppColors.muted,
            ),
          ),
        ),
      ),
    );
  }
}
