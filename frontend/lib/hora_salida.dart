// Hora del viaje para calcular rutas, como «Salir ahora ▾» en Google Maps.
//
// Por defecto las rutas se calculan con la hora del teléfono («Salir ahora»).
// Solo si el usuario lo elige se usa otra: «Salir a las» o «Llegar a las», con
// día y hora. El backend estima cada ruta con la simulación de la franja de esa
// hora; con «Llegar a las» además dice a qué hora hay que salir.
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'main.dart' show subdued, yellow;

/// Cómo se fija la hora del viaje.
enum TipoHora { ahora, salirA, llegarA }

/// Hora del viaje elegida por el usuario.
class HoraViaje {
  /// Salir ahora: la hora del teléfono en el momento de calcular.
  const HoraViaje.ahora() : tipo = TipoHora.ahora, momento = null;

  /// Salir a una hora fija.
  const HoraViaje.salirA(DateTime this.momento) : tipo = TipoHora.salirA;

  /// Llegar a una hora fija.
  const HoraViaje.llegarA(DateTime this.momento) : tipo = TipoHora.llegarA;

  final TipoHora tipo;

  /// Hora local elegida; null en «Salir ahora».
  final DateTime? momento;

  bool get esAhora => tipo == TipoHora.ahora;

  /// Hora de salida que se envía al backend; null = la del teléfono al calcular.
  DateTime? get salida => tipo == TipoHora.salirA ? momento : null;

  /// Hora de llegada que se envía al backend, si se eligió «Llegar a las».
  DateTime? get llegada => tipo == TipoHora.llegarA ? momento : null;

  static const _dias = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];
  static const _meses = [
    'ene',
    'feb',
    'mar',
    'abr',
    'may',
    'jun',
    'jul',
    'ago',
    'sept',
    'oct',
    'nov',
    'dic',
  ];

  /// 08:05
  static String hhmm(DateTime m) =>
      '${m.hour.toString().padLeft(2, '0')}:${m.minute.toString().padLeft(2, '0')}';

  /// «Hoy», «Mañana» o «jue 4 dic».
  static String nombreDia(DateTime dia, DateTime hoy) {
    final dias = diasEntre(hoy, dia);
    if (dias == 0) return 'Hoy';
    if (dias == 1) return 'Mañana';
    return '${_dias[dia.weekday - 1]} ${dia.day} ${_meses[dia.month - 1]}';
  }

  /// Días de calendario de [a] a [b] (redondeado, por los cambios de horario).
  static int diasEntre(DateTime a, DateTime b) =>
      (DateTime(
                b.year,
                b.month,
                b.day,
              ).difference(DateTime(a.year, a.month, a.day)).inHours /
              24)
          .round();

  /// Texto del botón: «Salir ahora», «Salir a las 18:30», «Llegar mañana a
  /// las 08:00» o «Salir el jue 4 dic a las 08:00».
  String etiqueta([DateTime? ahora]) {
    final m = momento;
    if (m == null) return 'Salir ahora';
    final hoy = ahora ?? DateTime.now();
    final verbo = tipo == TipoHora.llegarA ? 'Llegar' : 'Salir';
    final dias = diasEntre(hoy, m);
    final cuando = switch (dias) {
      0 => '',
      1 => ' mañana',
      -1 => ' ayer',
      _ => ' el ${nombreDia(m, hoy)}',
    };
    return '$verbo$cuando a las ${hhmm(m)}';
  }
}

/// Botón «🕒 Salir ahora ▾». Si el usuario eligió otra hora, va resaltado.
class BotonHoraSalida extends StatelessWidget {
  const BotonHoraSalida({
    super.key,
    required this.hora,
    required this.alCambiar,
    this.ahora,
  });

  final HoraViaje hora;
  final ValueChanged<HoraViaje> alCambiar;

  /// Reloj (para las pruebas); null = el del teléfono.
  final DateTime Function()? ahora;

  @override
  Widget build(BuildContext context) {
    final elegida = !hora.esAhora;
    return Align(
      alignment: Alignment.centerLeft,
      child: OutlinedButton.icon(
        key: const Key('departure-time'),
        onPressed: () async {
          final nueva = await elegirHoraViaje(context, hora, ahora: ahora);
          if (nueva != null) alCambiar(nueva);
        },
        style: OutlinedButton.styleFrom(
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.only(left: 10, right: 4),
          minimumSize: const Size(0, 32),
          foregroundColor: elegida ? yellow : Colors.white,
          backgroundColor: elegida
              ? yellow.withValues(alpha: .12)
              : Colors.transparent,
          side: BorderSide(color: elegida ? yellow : const Color(0xFF454A53)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        icon: const Icon(Icons.schedule, size: 15),
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              hora.etiqueta(ahora?.call()),
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
            ),
            const Icon(Icons.arrow_drop_down, size: 18),
          ],
        ),
      ),
    );
  }
}

/// Hoja para elegir la hora del viaje: «Salir a las» o «Llegar a las», el día
/// (hoy y los 6 siguientes) y la hora. «Salir ahora» vuelve a la hora del
/// teléfono. Devuelve null si se cierra sin elegir.
Future<HoraViaje?> elegirHoraViaje(
  BuildContext context,
  HoraViaje actual, {
  DateTime Function()? ahora,
}) {
  final hoy = (ahora ?? DateTime.now)();
  final inicial = actual.momento ?? hoy;
  var tipo = actual.tipo == TipoHora.llegarA
      ? TipoHora.llegarA
      : TipoHora.salirA;
  var dia = HoraViaje.diasEntre(hoy, inicial).clamp(0, 6);
  var hora = inicial.hour;
  var minuto = inicial.minute;
  return showModalBottomSheet<HoraViaje>(
    context: context,
    backgroundColor: const Color(0xFF20242C),
    constraints: const BoxConstraints(maxWidth: 430),
    builder: (hoja) => StatefulBuilder(
      builder: (context, actualizar) => SafeArea(
        child: Padding(
          key: const Key('departure-sheet'),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<TipoHora>(
                segments: const [
                  ButtonSegment(
                    value: TipoHora.salirA,
                    label: Text('Salir a las', key: Key('tab-depart')),
                  ),
                  ButtonSegment(
                    value: TipoHora.llegarA,
                    label: Text('Llegar a las', key: Key('tab-arrive')),
                  ),
                ],
                selected: {tipo},
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: yellow,
                  selectedForegroundColor: const Color(0xFF161A21),
                ),
                onSelectionChanged: (s) => actualizar(() => tipo = s.first),
              ),
              const SizedBox(height: 12),
              DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  key: const Key('departure-day'),
                  value: dia,
                  isExpanded: true,
                  dropdownColor: const Color(0xFF20242C),
                  style: const TextStyle(fontSize: 14, color: Colors.white),
                  items: [
                    for (var i = 0; i < 7; i++)
                      DropdownMenuItem(
                        value: i,
                        child: Text(
                          HoraViaje.nombreDia(
                            DateTime(hoy.year, hoy.month, hoy.day + i),
                            hoy,
                          ),
                        ),
                      ),
                  ],
                  onChanged: (v) => actualizar(() => dia = v ?? dia),
                ),
              ),
              SizedBox(
                height: 150,
                child: CupertinoTheme(
                  data: const CupertinoThemeData(
                    brightness: Brightness.dark,
                    textTheme: CupertinoTextThemeData(
                      dateTimePickerTextStyle: TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                      ),
                    ),
                  ),
                  child: CupertinoDatePicker(
                    key: const Key('departure-clock'),
                    mode: CupertinoDatePickerMode.time,
                    use24hFormat: true,
                    initialDateTime: DateTime(2000, 1, 1, hora, minuto),
                    onDateTimeChanged: (t) {
                      hora = t.hour;
                      minuto = t.minute;
                    },
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  TextButton(
                    key: const Key('depart-now'),
                    onPressed: () =>
                        Navigator.pop(hoja, const HoraViaje.ahora()),
                    child: const Text(
                      'Salir ahora',
                      style: TextStyle(color: subdued),
                    ),
                  ),
                  const Spacer(),
                  FilledButton(
                    key: const Key('departure-done'),
                    style: FilledButton.styleFrom(
                      backgroundColor: yellow,
                      foregroundColor: const Color(0xFF161A21),
                    ),
                    onPressed: () {
                      final m = DateTime(
                        hoy.year,
                        hoy.month,
                        hoy.day + dia,
                        hora,
                        minuto,
                      );
                      Navigator.pop(
                        hoja,
                        tipo == TipoHora.llegarA
                            ? HoraViaje.llegarA(m)
                            : HoraViaje.salirA(m),
                      );
                    },
                    child: const Text('Listo'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
