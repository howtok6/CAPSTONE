// Mapa de las simulaciones fijas: el mismo estilo 3D low poly de la app, con
// las calles coloreadas por congestión, las rutas, los semáforos y los autos.
//
// Todo va en fuentes GeoJSON de MapLibre (una por capa) que se reemplazan
// cuando cambian: la congestión cada 15 s simulados, los autos y semáforos en
// cada cuadro. Así el mapa se mueve fluido aunque haya cientos de calles.
//
// Como en lib/mapa_low_poly.dart, la pantalla no habla con MapLibre: le pasa
// una [EscenaSimulacion] y le pide movimientos con [ControlMapaSimulacion], y
// las pruebas pueden usar un mapa falso.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

import 'mapa_low_poly.dart';

/// Línea del mapa (una calle o una ruta).
class LineaEscena {
  const LineaEscena(
    this.puntos,
    this.color, {
    this.ancho = 4,
    this.opacidad = 1,
  });
  final List<LatLng> puntos;
  final String color;
  final double ancho;
  final double opacidad;
}

/// Punto del mapa (auto, semáforo, origen o destino), con etiqueta opcional.
class PuntoEscena {
  const PuntoEscena(
    this.punto,
    this.color, {
    this.radio = 6,
    this.borde = '#0E1726',
    this.anchoBorde = 1.5,
    this.etiqueta,
    this.etiquetaAbajo = false,
  });
  final LatLng punto;
  final String color;
  final double radio;
  final String borde;
  final double anchoBorde;
  final String? etiqueta;

  /// Etiqueta debajo del punto en vez de arriba.
  final bool etiquetaAbajo;
}

/// Lo que la pantalla le entrega al mapa en cada cuadro.
class EscenaSimulacion {
  const EscenaSimulacion({
    required this.control,
    required this.paleta,
    required this.encuadre,
    required this.calles,
    required this.versionCalles,
    required this.rutas,
    required this.versionRutas,
    required this.semaforos,
    required this.autos,
    required this.marcas,
    this.margenIzquierdo = 0,
    this.margenInferior = 0,
  });
  final ControlMapaSimulacion control;
  final PaletaMapa paleta;

  /// Puntos que debe abarcar la cámara al abrir.
  final List<LatLng> encuadre;

  /// Calles coloreadas por congestión; solo se redibujan si cambia
  /// [versionCalles].
  final List<LineaEscena> calles;
  final String versionCalles;

  /// Rutas de los autos; solo se redibujan si cambia [versionRutas].
  final List<LineaEscena> rutas;
  final String versionRutas;

  final List<PuntoEscena> semaforos;
  final List<PuntoEscena> autos;

  /// Origen, destino y lugares de los desvíos.
  final List<PuntoEscena> marcas;

  /// Lo que tapan los paneles: a la izquierda (vista web) y abajo (celular).
  final double margenIzquierdo;
  final double margenInferior;
}

typedef ConstructorMapaSimulacion = Widget Function(EscenaSimulacion escena);

/// Movimientos que la pantalla le pide al mapa.
class ControlMapaSimulacion {
  void Function(List<LatLng> puntos)? _encuadrar;
  void Function(LatLng punto, double zoom)? _seguir;

  /// Encuadra todos los [puntos].
  void encuadrar(List<LatLng> puntos) => _encuadrar?.call(puntos);

  /// Centra la cámara en [punto] (para seguir a un auto).
  void seguir(LatLng punto, {double zoom = 15.5}) => _seguir?.call(punto, zoom);
}

/// El mapa real, con MapLibre.
class MapaSimulacion extends StatefulWidget {
  const MapaSimulacion(this.escena, {super.key});
  final EscenaSimulacion escena;

  @override
  State<MapaSimulacion> createState() => _MapaSimulacionState();
}

class _MapaSimulacionState extends State<MapaSimulacion> {
  ml.MapLibreMapController? _mapa;
  bool _listo = false;
  String? _versionCalles, _versionRutas;
  List<String>? _firmaPuntos;
  bool _ocupado = false, _pendiente = false;
  VoidCallback? _movimientoPendiente;

  static const _fuentes = [
    'sf-calles',
    'sf-rutas',
    'sf-semaforos',
    'sf-marcas',
    'sf-autos',
  ];

  @override
  void initState() {
    super.initState();
    _conectar();
  }

  void _conectar() {
    final c = widget.escena.control;
    c._encuadrar = (p) => _cuandoEsteListo(() => _encuadrar(p));
    c._seguir = (p, z) => _cuandoEsteListo(() => _seguir(p, z));
  }

  void _cuandoEsteListo(VoidCallback mov) {
    if (_listo && _mapa != null) {
      mov();
    } else {
      _movimientoPendiente = mov;
    }
  }

  static ml.LatLng _ml(LatLng p) => ml.LatLng(p.latitude, p.longitude);

  Future<void> _encuadrar(List<LatLng> puntos) async {
    final mapa = _mapa;
    if (mapa == null || puntos.isEmpty) return;
    var s = puntos.first.latitude, n = s;
    var w = puntos.first.longitude, e = w;
    for (final p in puntos) {
      s = math.min(s, p.latitude);
      n = math.max(n, p.latitude);
      w = math.min(w, p.longitude);
      e = math.max(e, p.longitude);
    }
    await mapa.animateCamera(
      ml.CameraUpdate.newLatLngBounds(
        ml.LatLngBounds(southwest: ml.LatLng(s, w), northeast: ml.LatLng(n, e)),
        left: 40 + widget.escena.margenIzquierdo,
        top: 70,
        right: 40,
        bottom: 40 + widget.escena.margenInferior,
      ),
    );
  }

  void _seguir(LatLng p, double zoom) {
    final mapa = _mapa;
    if (mapa == null) return;
    final cam = mapa.cameraPosition;
    mapa.moveCamera(
      ml.CameraUpdate.newCameraPosition(
        ml.CameraPosition(
          target: _ml(p),
          zoom: cam == null || (cam.zoom - zoom).abs() > 2.5 ? zoom : cam.zoom,
          tilt: cam?.tilt ?? 45,
          bearing: cam?.bearing ?? 0,
        ),
      ),
    );
  }

  @override
  void didUpdateWidget(MapaSimulacion anterior) {
    super.didUpdateWidget(anterior);
    if (anterior.escena.control != widget.escena.control) _conectar();
    if (anterior.escena.paleta.id != widget.escena.paleta.id) {
      // Otra paleta recrea el mapa con su estilo; las capas se vuelven a poner.
      _mapa = null;
      _listo = false;
      _versionCalles = _versionRutas = _firmaPuntos = null;
      return;
    }
    _actualizar();
  }

  /// Aplica la escena actual. Si ya hay una actualización en curso, se marca
  /// pendiente y se repite al terminar con la escena más nueva (no se encolan
  /// cuadros viejos).
  void _actualizar() {
    if (!_listo || _mapa == null) return;
    if (_ocupado) {
      _pendiente = true;
      return;
    }
    _ocupado = true;
    _aplicar().whenComplete(() {
      _ocupado = false;
      if (_pendiente && mounted) {
        _pendiente = false;
        _actualizar();
      }
    });
  }

  Map<String, dynamic> _lineas(List<LineaEscena> lineas) => {
    'type': 'FeatureCollection',
    'features': [
      for (final l in lineas)
        if (l.puntos.length >= 2)
          {
            'type': 'Feature',
            'properties': {'c': l.color, 'w': l.ancho, 'o': l.opacidad},
            'geometry': {
              'type': 'LineString',
              'coordinates': [
                for (final p in l.puntos) [p.longitude, p.latitude],
              ],
            },
          },
    ],
  };

  Map<String, dynamic> _puntos(List<PuntoEscena> puntos) => {
    'type': 'FeatureCollection',
    'features': [
      for (final p in puntos)
        {
          'type': 'Feature',
          'properties': {
            'c': p.color,
            'r': p.radio,
            'b': p.borde,
            'bw': p.anchoBorde,
            't': p.etiqueta ?? '',
            'd': p.etiquetaAbajo ? 1 : 0,
          },
          'geometry': {
            'type': 'Point',
            'coordinates': [p.punto.longitude, p.punto.latitude],
          },
        },
    ],
  };

  String _firma(List<PuntoEscena> puntos) => [
    for (final p in puntos)
      '${p.punto.latitude.toStringAsFixed(6)},${p.punto.longitude.toStringAsFixed(6)},${p.color},${p.radio},${p.etiqueta}',
  ].join('|');

  Future<void> _aplicar() async {
    final mapa = _mapa;
    if (mapa == null) return;
    final e = widget.escena;
    try {
      if (_versionCalles != e.versionCalles) {
        _versionCalles = e.versionCalles;
        await mapa.setGeoJsonSource('sf-calles', _lineas(e.calles));
      }
      if (_versionRutas != e.versionRutas) {
        _versionRutas = e.versionRutas;
        await mapa.setGeoJsonSource('sf-rutas', _lineas(e.rutas));
      }
      // Cada capa de puntos se reemplaza solo si cambió: los autos se mueven
      // en cada cuadro, los semáforos cambian de color cada tanto y las marcas
      // casi nunca.
      final firmas = [_firma(e.semaforos), _firma(e.marcas), _firma(e.autos)];
      const fuentes = ['sf-semaforos', 'sf-marcas', 'sf-autos'];
      final puntos = [e.semaforos, e.marcas, e.autos];
      _firmaPuntos ??= List.filled(3, '');
      for (var i = 0; i < 3; i++) {
        if (_firmaPuntos![i] != firmas[i]) {
          _firmaPuntos![i] = firmas[i];
          await mapa.setGeoJsonSource(fuentes[i], _puntos(puntos[i]));
        }
      }
    } catch (_) {
      // El estilo se está recargando (p. ej., cambio de tema): se reintenta
      // en el próximo cuadro.
      _versionCalles = _versionRutas = _firmaPuntos = null;
    }
  }

  static const _vacio = {'type': 'FeatureCollection', 'features': <Object>[]};

  Future<void> _ponerCapas() async {
    final mapa = _mapa;
    if (mapa == null) return;
    for (final f in _fuentes) {
      await mapa.addGeoJsonSource(f, _vacio);
    }
    // Rutas: una franja ancha y translúcida debajo de la congestión.
    await mapa.addLineLayer(
      'sf-rutas',
      'sf-rutas',
      ml.LineLayerProperties(
        lineColor: ['get', 'c'],
        lineWidth: ['get', 'w'],
        lineOpacity: ['get', 'o'],
        lineCap: 'round',
        lineJoin: 'round',
      ),
      enableInteraction: false,
    );
    // Congestión: cada sentido corrido hacia su derecha, para que los dos
    // sentidos de una avenida se vean lado a lado.
    await mapa.addLineLayer(
      'sf-calles',
      'sf-calles',
      ml.LineLayerProperties(
        lineColor: ['get', 'c'],
        lineOpacity: ['get', 'o'],
        lineWidth: [
          'interpolate',
          ['linear'],
          ['zoom'],
          12,
          1.2,
          15,
          3,
          18,
          6,
        ],
        lineOffset: [
          'interpolate',
          ['linear'],
          ['zoom'],
          12,
          0.8,
          15,
          2,
          18,
          4,
        ],
        lineCap: 'round',
        lineJoin: 'round',
      ),
      enableInteraction: false,
    );
    final circulo = ml.CircleLayerProperties(
      circleColor: ['get', 'c'],
      circleRadius: ['get', 'r'],
      circleStrokeColor: ['get', 'b'],
      circleStrokeWidth: ['get', 'bw'],
      circlePitchAlignment: 'map',
    );
    for (final f in ['sf-semaforos', 'sf-marcas', 'sf-autos']) {
      await mapa.addCircleLayer(f, f, circulo, enableInteraction: false);
    }
    for (final f in ['sf-marcas', 'sf-autos']) {
      await mapa.addSymbolLayer(
        f,
        '$f-texto',
        ml.SymbolLayerProperties(
          textField: ['get', 't'],
          textFont: fuenteMapa,
          textSize: f == 'sf-autos' ? 12 : 11,
          // La etiqueta de un auto va arriba o abajo (propiedad «d»), para
          // que las de dos autos juntos no se tapen.
          textOffset: f == 'sf-autos'
              ? [
                  'case',
                  [
                    '==',
                    ['get', 'd'],
                    1,
                  ],
                  [
                    'literal',
                    [0, 1.7],
                  ],
                  [
                    'literal',
                    [0, -1.7],
                  ],
                ]
              : [
                  'literal',
                  [0, 0],
                ],
          textAllowOverlap: true,
          textIgnorePlacement: true,
          textColor: f == 'sf-autos' ? '#FFFFFF' : '#0E1726',
          textHaloColor: f == 'sf-autos' ? '#0E1726' : '#FFFFFF',
          textHaloWidth: f == 'sf-autos' ? 1.6 : 0,
        ),
        enableInteraction: false,
      );
    }
  }

  static bool get _plataformaSinMapa =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.linux);

  @override
  Widget build(BuildContext context) {
    final e = widget.escena;
    if (_plataformaSinMapa) {
      return ColoredBox(
        color: Color(int.parse('FF${e.paleta.fondo.substring(1)}', radix: 16)),
        child: const Center(
          child: Text(
            'El mapa 3D funciona en Android, iOS y web',
            style: TextStyle(color: Color(0xFF8A909B), fontSize: 12),
          ),
        ),
      );
    }
    final centro = e.encuadre.isEmpty
        ? const LatLng(-33.42, -70.6)
        : LatLng(
            e.encuadre.map((p) => p.latitude).reduce((a, b) => a + b) /
                e.encuadre.length,
            e.encuadre.map((p) => p.longitude).reduce((a, b) => a + b) /
                e.encuadre.length,
          );
    return ml.MapLibreMap(
      key: ValueKey(e.paleta.id),
      styleString: estiloLowPoly(e.paleta),
      initialCameraPosition: ml.CameraPosition(
        target: _ml(centro),
        zoom: 13.5,
        tilt: 40,
        bearing: -15,
      ),
      trackCameraPosition: true,
      // En el celular el panel tapa la parte de abajo y el título la de
      // arriba: sin brújula, y la atribución arriba a la derecha bajo el título.
      compassEnabled: e.margenIzquierdo > 0,
      compassViewPosition: ml.CompassViewPosition.topRight,
      compassViewMargins: const math.Point(12, 12),
      attributionButtonPosition: e.margenIzquierdo == 0
          ? ml.AttributionButtonPosition.topRight
          : ml.AttributionButtonPosition.bottomRight,
      attributionButtonMargins: e.margenIzquierdo == 0
          ? const math.Point(10, 70)
          : null,
      gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
        Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
      },
      onMapCreated: (c) => _mapa = c,
      onStyleLoadedCallback: () async {
        await _ponerCapas();
        _listo = true;
        _versionCalles = _versionRutas = _firmaPuntos = null;
        final mov = _movimientoPendiente;
        _movimientoPendiente = null;
        if (mov != null) {
          mov();
        } else {
          unawaited(_encuadrar(widget.escena.encuadre));
        }
        _actualizar();
      },
    );
  }
}
