// Vista limpia al abrir, recorridos de demostración en «Configuración» y
// teclado encima de la app (arreglos de interfaz del 1-dic).
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:mockup/main.dart';
import 'package:mockup/proponer_ruta.dart';
import 'package:mockup/rutas_osm.dart';
import 'package:mockup/tema.dart';
import 'package:mockup/via_api.dart';

import 'apoyo.dart';

http.Response _json(Object cuerpo) => http.Response.bytes(
  utf8.encode(jsonEncode(cuerpo)),
  200,
  headers: {'content-type': 'application/json'},
);

const _destino = LatLng(-33.4372, -70.6346);

final _ruta = {
  'distancia_km': 4.5,
  'duracion_min': 12.0,
  'trazado': [
    [-33.4378, -70.6504],
    [-33.4372, -70.6346],
  ],
  'pasos': [
    {'tipo': 'depart', 'calle': 'Av. Andrés Bello', 'distancia_m': 100.0},
  ],
  'semaforos': <Object>[],
  'recomendada': true,
  'motivo': 'La más rápida.',
};

/// Pantalla principal sin simulación (modo demo) y sin ubicación, con los
/// recorridos de demostración como vienen por defecto (apagados).
Future<MapaFalso> _abrir(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final backend = MockClient((req) async {
    switch (req.url.path) {
      case '/v1/lugares/inverso':
        return _json({
          'nombre': 'Plaza Italia',
          'lat': _destino.latitude,
          'lon': _destino.longitude,
        });
      case '/v1/rutas':
        return _json([_ruta]);
    }
    return http.Response('', 503);
  });
  final mapa = MapaFalso();
  await tester.pumpWidget(
    MaterialApp(
      home: MobilityPage(
        api: ViaApi(baseUrl: 'http://api.test', client: backend),
        buscador: BuscadorLugares(baseUrl: 'http://api.test', client: backend),
        enrutador: Enrutador(baseUrl: 'http://api.test', client: backend),
        ubicacion: sinGps(),
        constructorMapa: mapa.construir,
      ),
    ),
  );
  await tester.pump();
  return mapa;
}

/// Abre «Configuración», cambia el interruptor de los recorridos de
/// demostración y vuelve a la pantalla principal.
Future<void> _cambiarDemo(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('settings-button')));
  await tester.pumpAndSettle();
  expect(find.text('Configuración'), findsOneWidget);
  await tester.tap(find.byKey(const Key('demo-routes-switch')));
  await tester.pumpAndSettle();
  await tester.pageBack();
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('settings-page')), findsNothing);
}

void main() {
  testWidgets('Al abrir la app la vista está limpia', (tester) async {
    final mapa = await _abrir(tester);
    for (final k in ['route-controls', 'traffic-panel', 'route-selector']) {
      expect(find.byKey(Key(k)), findsNothing, reason: k);
    }
    expect(find.text('Iniciar recorrido'), findsNothing);
    expect(find.text('↑  Continúa por Av. Alameda'), findsNothing);
    // El encabezado lleva solo la lupa y el engranaje: sin la marca «vía»,
    // sin la etiqueta DEMO / EN VIVO y sin el estado de la ubicación.
    for (final t in ['vía', 'DEMO', 'EN VIVO', 'Sin ubicación', 'Exacta']) {
      expect(find.text(t), findsNothing, reason: t);
    }
    for (final k in [
      'search-button',
      'layers-button',
      'recenter',
      'settings-button',
    ]) {
      expect(find.byKey(Key(k)), findsOneWidget, reason: k);
    }
    // Ni ruta ni semáforos dibujados en el mapa.
    expect(mapa.ultimo!.trazados.every((t) => t.isEmpty), isTrue);
    expect(mapa.ultimo!.semaforos, isEmpty);
  });

  testWidgets('El tema oscuro o claro se elige en «Configuración»', (
    tester,
  ) async {
    addTearDown(() {
      aplicarTema(ModoTema.oscuro, guardar: false);
      ProponerRutaPageEstado.reiniciarPaleta();
    });
    final mapa = await _abrir(tester);
    Color colorLupa() => tester
        .widget<Icon>(
          find.descendant(
            of: find.byKey(const Key('search-button')),
            matching: find.byType(Icon),
          ),
        )
        .color!;

    // Parte en oscuro, con el mapa «Noche» y la lupa en el celeste del acento.
    expect(paleta.modo, ModoTema.oscuro);
    expect(colorLupa(), PaletaVia.oscuro.acento);
    expect(mapa.ultimo!.paleta.id, 'noche');

    await tester.tap(find.byKey(const Key('settings-button')));
    await tester.pumpAndSettle();
    expect(find.text('APARIENCIA'), findsOneWidget);
    expect(find.text('Oscuro, para conducir'), findsOneWidget);
    await tester.tap(find.byKey(const Key('theme-light')));
    await tester.pumpAndSettle();
    expect(paleta.modo, ModoTema.claro);
    expect(find.text('Claro, para el día'), findsOneWidget);

    // De vuelta en el mapa: todo con la paleta clara y el mapa «Maqueta».
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(colorLupa(), PaletaVia.claro.acento);
    expect(mapa.ultimo!.paleta.id, 'maqueta');

    // Y se puede volver a oscuro.
    await tester.tap(find.byKey(const Key('settings-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('theme-dark')));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(colorLupa(), PaletaVia.oscuro.acento);
    expect(mapa.ultimo!.paleta.id, 'noche');
    expect(tester.takeException(), isNull);
  });

  testWidgets('La ubicación se configura en «Configuración»', (tester) async {
    await _abrir(tester);
    await tester.tap(find.byKey(const Key('settings-button')));
    await tester.pumpAndSettle();
    expect(find.text('UBICACIÓN'), findsOneWidget);
    expect(find.text('Compartir ubicación'), findsOneWidget);
    expect(find.text('Sin ubicación'), findsOneWidget);

    // Tocarla abre la hoja de ubicación; al elegir exacta se actualiza.
    await tester.tap(find.byKey(const Key('location-settings')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('location-sheet')), findsOneWidget);
    await tester.tap(find.byKey(const Key('location-exact')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('location-continue')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings-page')), findsOneWidget);
    expect(find.text('Exacta'), findsOneWidget);
  });

  testWidgets('«Configuración» activa y apaga los recorridos de demostración', (
    tester,
  ) async {
    await _abrir(tester);
    await _cambiarDemo(tester);

    // Vuelve todo lo de la demostración: selector, semáforo y recorrido.
    expect(find.byKey(const Key('route-controls')), findsOneWidget);
    expect(find.byKey(const Key('traffic-panel')), findsOneWidget);
    expect(find.text('Bustamante · 4,8 km'), findsOneWidget);
    await tester.tap(find.text('Iniciar recorrido'));
    await tester.pumpAndSettle();
    expect(find.text('Finalizar recorrido'), findsOneWidget);

    // Durante un recorrido el interruptor queda bloqueado.
    await tester.tap(find.byKey(const Key('settings-button')));
    await tester.pumpAndSettle();
    final interruptor = tester.widget<SwitchListTile>(
      find.byKey(const Key('demo-routes-switch')),
    );
    expect(interruptor.value, isTrue);
    expect(interruptor.onChanged, isNull);
    expect(
      find.text('Finaliza el recorrido en curso para cambiarlo'),
      findsOneWidget,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finalizar recorrido'));
    await tester.pumpAndSettle();

    // Apagarlos deja la vista limpia otra vez.
    await _cambiarDemo(tester);
    expect(find.byKey(const Key('route-controls')), findsNothing);
    expect(find.byKey(const Key('traffic-panel')), findsNothing);
  });

  testWidgets(
    'Sin recorridos de demostración, una ruta del usuario muestra su panel',
    (tester) async {
      final mapa = await _abrir(tester);
      mapa.ultimo!.alTocar(_destino);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('use-alternative')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('route-controls')), findsOneWidget);
      expect(find.text('Iniciar recorrido'), findsOneWidget);
      expect(find.textContaining('★'), findsOneWidget);
      expect(find.text('Bustamante · 4,8 km'), findsNothing);
      // El semáforo aparece recién al iniciar el recorrido.
      expect(find.byKey(const Key('traffic-panel')), findsNothing);
      expect(mapa.ultimo!.trazados.single, isNotEmpty);
    },
  );

  testWidgets('El teclado va encima de la app sin achicarla', (tester) async {
    await _abrir(tester);
    addTearDown(tester.view.resetViewInsets);
    await tester.tap(find.byKey(const Key('search-button')));
    await tester.pumpAndSettle();
    final vista = tester.getRect(find.byKey(const Key('driving-view')));
    final barra = tester.getRect(find.byKey(const Key('search-bar')));
    final capas = tester.getRect(find.byKey(const Key('layers-button')));

    // Teclado de 336 px, como el de un teléfono.
    tester.view.viewInsets = const FakeViewPadding(bottom: 336);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(const Key('driving-view'))), vista);
    expect(tester.getRect(find.byKey(const Key('search-bar'))), barra);
    expect(tester.getRect(find.byKey(const Key('layers-button'))), capas);
    expect(tester.takeException(), isNull);
  });

  testWidgets('La lupa ofrece «Proponer ruta con paradas»', (tester) async {
    await _abrir(tester);
    await tester.tap(find.byKey(const Key('search-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('search-propose-route')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('search-bar')), findsNothing);
    expect(find.byKey(const Key('place-search')), findsOneWidget);
  });
}
