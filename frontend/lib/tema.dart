// Temas de «Vía»: oscuro (por defecto, para conducir) y claro (de día). Cada
// uno tiene su paleta: neutros, un acento para las acciones y colores de
// tráfico y semáforo que no se confunden con el acento. Se elige en
// «Configuración» y la elección se guarda en el teléfono.
//
// Contraste (WCAG) medido contra la superficie: todo el texto ≥ 4,5:1; los
// colores que solo van en líneas y puntos del mapa, ≥ 3:1. Propuesta del
// 1-dic-2026 (canvas de diseño, artboard «10 · Paleta»).

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'rutas_osm.dart' show NivelTrafico;

enum ModoTema { oscuro, claro }

class PaletaVia {
  const PaletaVia({
    required this.modo,
    required this.fondo,
    required this.superficie,
    required this.superficieOpaca,
    required this.elevada,
    required this.borde,
    required this.texto,
    required this.textoSecundario,
    required this.acento,
    required this.sobreAcento,
    required this.verde,
    required this.ambar,
    required this.rojo,
    required this.sinDato,
    required this.sombra,
  });

  final ModoTema modo;

  /// Pantalla, hojas y fondo de las luces del semáforo.
  final Color fondo;

  /// Tarjetas y paneles sobre el mapa (algo translúcidas).
  final Color superficie;
  final Color superficieOpaca;

  /// Menús desplegables, luces apagadas, chips sin elegir.
  final Color elevada;
  final Color borde;
  final Color texto;
  final Color textoSecundario;

  /// Botones, íconos activos y ruta elegida.
  final Color acento;

  /// Texto e íconos sobre el acento.
  final Color sobreAcento;

  /// Tráfico y semáforo: fluido / verde, moderado / ámbar, congestionado /
  /// rojo, sin dato / apagado.
  final Color verde;
  final Color ambar;
  final Color rojo;
  final Color sinDato;
  final Color sombra;

  Brightness get brillo =>
      modo == ModoTema.oscuro ? Brightness.dark : Brightness.light;

  static const oscuro = PaletaVia(
    modo: ModoTema.oscuro,
    fondo: Color(0xFF0B1220),
    superficie: Color(0xF5131C2E),
    superficieOpaca: Color(0xFF131C2E),
    elevada: Color(0xFF1B2740),
    borde: Color(0xFF2A3854),
    texto: Color(0xFFE6EBF3),
    textoSecundario: Color(0xFF9BA7BC),
    acento: Color(0xFF38B2EC),
    sobreAcento: Color(0xFF04131D),
    verde: Color(0xFF34C77B),
    ambar: Color(0xFFF5B83D),
    rojo: Color(0xFFF0626A),
    sinDato: Color(0xFF6C7A93),
    sombra: Color(0x47000000),
  );

  static const claro = PaletaVia(
    modo: ModoTema.claro,
    fondo: Color(0xFFF4F6F9),
    superficie: Color(0xF7FFFFFF),
    superficieOpaca: Color(0xFFFFFFFF),
    elevada: Color(0xFFEEF2F7),
    borde: Color(0xFFD5DCE6),
    texto: Color(0xFF0E1726),
    textoSecundario: Color(0xFF516076),
    acento: Color(0xFF0B72B9),
    sobreAcento: Color(0xFFFFFFFF),
    verde: Color(0xFF17844B),
    ambar: Color(0xFF9A6500),
    rojo: Color(0xFFC93C44),
    sinDato: Color(0xFF8592A6),
    sombra: Color(0x1F0E1726),
  );

  static PaletaVia de(ModoTema m) => m == ModoTema.oscuro ? oscuro : claro;

  /// Color en hexadecimal (#RRGGBB) para el mapa.
  static String hex(Color c) =>
      '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  /// Color de un nivel de tráfico en esta paleta.
  Color nivel(NivelTrafico n) => switch (n) {
    NivelTrafico.fluido => verde,
    NivelTrafico.moderado => ambar,
    NivelTrafico.congestionado => rojo,
    NivelTrafico.sinDato => sinDato,
  };
}

/// Paleta vigente. Las pantallas la leen al construirse; la cambia
/// [aplicarTema], que también avisa por [temaCambio] para que se redibujen.
PaletaVia paleta = PaletaVia.oscuro;
final temaCambio = ValueNotifier<ModoTema>(ModoTema.oscuro);

// Atajos para los colores más usados.
Color get acento => paleta.acento;
Color get sobreAcento => paleta.sobreAcento;
Color get surface => paleta.superficie;
Color get subdued => paleta.textoSecundario;
Color get borde => paleta.borde;
Color get elevada => paleta.elevada;
Color get fondo => paleta.fondo;
Color get textoPrincipal => paleta.texto;

/// Rojo de error y de semáforo en rojo (útil donde `paleta` se refiere a otra
/// cosa, como la paleta del mapa en «Proponer ruta»).
Color get colorError => paleta.rojo;

/// Cambia el tema de toda la app y lo guarda.
void aplicarTema(ModoTema modo, {bool guardar = true}) {
  paleta = PaletaVia.de(modo);
  temaCambio.value = modo;
  if (guardar) _guardarTema(modo);
}

const _claveTema = 'tema_app';

/// Tema guardado; oscuro si no hay o si no se puede leer.
Future<ModoTema> cargarTemaGuardado() async {
  try {
    final p = await SharedPreferences.getInstance();
    return p.getString(_claveTema) == 'claro'
        ? ModoTema.claro
        : ModoTema.oscuro;
  } catch (_) {
    return ModoTema.oscuro;
  }
}

Future<void> _guardarTema(ModoTema modo) async {
  try {
    final p = await SharedPreferences.getInstance();
    await p.setString(_claveTema, modo.name);
  } catch (_) {
    // Sin almacenamiento (p. ej. en pruebas): el tema dura mientras la app
    // está abierta.
  }
}

/// Tema de Material (botones, interruptores, hojas, avisos) para la paleta.
ThemeData temaMaterial(PaletaVia p) => ThemeData(
  useMaterial3: true,
  brightness: p.brillo,
  scaffoldBackgroundColor: p.fondo,
  colorScheme: ColorScheme.fromSeed(
    seedColor: p.acento,
    brightness: p.brillo,
    primary: p.acento,
    onPrimary: p.sobreAcento,
    surface: p.superficieOpaca,
    onSurface: p.texto,
    error: p.rojo,
  ),
  dividerColor: p.borde,
  appBarTheme: AppBarTheme(
    backgroundColor: p.fondo,
    foregroundColor: p.texto,
    surfaceTintColor: Colors.transparent,
  ),
  bottomSheetTheme: BottomSheetThemeData(
    backgroundColor: p.superficieOpaca,
    surfaceTintColor: Colors.transparent,
  ),
  fontFamily: 'Segoe UI',
);
