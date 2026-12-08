// Apartado «Simulaciones fijas»: la lista de las dos simulaciones grabadas y
// el reproductor de cada una (mapa con la congestión, los autos y los
// semáforos; controles de tiempo; qué decidió Vía y el resultado).
//
// En el celular el mapa ocupa la pantalla y el panel va abajo (se puede
// achicar); en la vista web (ventana de 900 px o más) el panel va en una
// columna a la izquierda, como en la pantalla principal.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import 'mapa_low_poly.dart';
import 'mapa_simulacion.dart';
import 'simulaciones_fijas.dart';
import 'tema.dart';

/// Desde este ancho, panel a la izquierda (igual que la vista web de la app).
const _anchoWeb = 900.0;
const _anchoColumna = 400.0;

/// Velocidades de reproducción (veces el tiempo real).
const velocidadesReproduccion = [5.0, 10.0, 20.0, 40.0];

BoxDecoration _tarjeta() => BoxDecoration(
  color: surface,
  borderRadius: BorderRadius.circular(14),
  border: Border.all(color: borde),
  boxShadow: [
    BoxShadow(color: paleta.sombra, blurRadius: 18, offset: const Offset(0, 6)),
  ],
);

PaletaMapa get _paletaMapa =>
    paleta.modo == ModoTema.oscuro ? PaletaMapa.noche : PaletaMapa.maqueta;

/// Color del auto de referencia (sin Vía o con el programa fijo) y del de Vía.
Color get colorReferencia => paleta.modo == ModoTema.oscuro
    ? const Color(0xFFE6EBF3)
    : const Color(0xFF3A4558);
Color get colorVia => acento;

Color colorSemaforo(String c) => switch (c) {
  'g' => paleta.verde,
  'y' => paleta.ambar,
  'r' => paleta.rojo,
  _ => paleta.sinDato,
};

String nombreColor(String c) => switch (c) {
  'g' => 'verde',
  'y' => 'amarillo',
  'r' => 'rojo',
  _ => 'apagado',
};

String _autos(int n) => n == 1 ? '1 auto' : '$n autos';

String _km(double km) => km < 1
    ? '${(km * 1000).round()} m'
    : '${km.toStringAsFixed(1).replaceAll('.', ',')} km';

/// Explicación de un desvío del auto con Vía.
String textoDesvio(EventoDesvio e) {
  final evita = e.evita.isEmpty
      ? 'congestión más adelante'
      : e.evita
            .take(2)
            .map((c) => '${c.calle} (${_km(c.km)} a ${c.kmh.round()} km/h)')
            .join(' y ');
  final toma = e.toma.isEmpty ? 'otras calles' : e.toma.take(3).join(', ');
  return 'Vía vio congestión en $evita y cambió la ruta por $toma. '
      'Con el tráfico de ese momento, lo que faltaba tomaría '
      '${formatoMinutos(e.despuesS)} en vez de ${formatoMinutos(e.antesS)}.';
}

/// Explicación de una decisión del semáforo adaptativo. [calle] es la calle
/// de la ruta del auto.
String textoDecision(DecisionSemaforo d, String calle) {
  final ruta = calle.isEmpty ? 'la calle del auto' : calle;
  final otra = d.otra.isEmpty ? 'la transversal' : d.otra;
  String enOtra(String verbo) =>
      d.colaOtra > 0 ? 'en $otra $verbo ${d.colaOtra}' : 'en $otra no hay cola';
  String enRuta(String verbo) =>
      d.colaRuta > 0 ? 'en $ruta $verbo ${d.colaRuta}' : 'en $ruta no hay cola';
  return switch (d.tipo) {
    TipoDecision.daVerde =>
      d.colaRuta > 0
          ? 'Da verde a $ruta: hay ${_autos(d.colaRuta)} esperando; '
                '${enOtra('quedan')}.'
          : 'Da verde a $ruta; ${enOtra('quedan')}.',
    TipoDecision.extiende =>
      d.colaRuta > 0
          ? 'Alarga el verde de $ruta (${d.verdeS} s): aún hay '
                '${_autos(d.colaRuta)} detenidos; ${enOtra('esperan')}.'
          : 'Mantiene el verde de $ruta (${d.verdeS} s); ${enOtra('esperan')}.',
    TipoDecision.daPaso =>
      'Da paso a $otra, con ${_autos(d.colaOtra)} esperando; '
          '${enRuta('hay')}.',
    TipoDecision.mantieneOtra =>
      'Sigue en verde para $otra (${_autos(d.colaOtra)}); '
          '${enRuta('esperan')}.',
  };
}

/// Lista de las simulaciones fijas.
class SimulacionesFijasPage extends StatefulWidget {
  const SimulacionesFijasPage({super.key, this.bundle, this.constructorMapa});

  /// De dónde se leen los archivos; null usa los recursos de la app.
  final AssetBundle? bundle;

  /// Mapa del reproductor; null usa MapLibre.
  final ConstructorMapaSimulacion? constructorMapa;

  @override
  State<SimulacionesFijasPage> createState() => _SimulacionesFijasPageState();
}

class _SimulacionesFijasPageState extends State<SimulacionesFijasPage> {
  final _cargadas = <String, Future<SimulacionFija>>{};

  Future<SimulacionFija> _cargar(InfoSimulacion info) => _cargadas.putIfAbsent(
    info.id,
    () => SimulacionFija.cargar(info, bundle: widget.bundle),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    key: const Key('simulaciones-fijas'),
    appBar: AppBar(
      title: const Text(
        'Simulaciones fijas',
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              Text(
                'Dos recorridos grabados en la simulación de Las Condes y '
                'Providencia en la punta tarde. Muestran lo que resuelve Vía '
                'y se ven igual en el celular y en la web, sin conexión.',
                style: TextStyle(fontSize: 13, color: subdued, height: 1.4),
              ),
              const SizedBox(height: 14),
              for (final (i, info) in catalogoSimulaciones.indexed) ...[
                _tarjetaSimulacion(i + 1, info),
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
      ),
    ),
  );

  Widget _tarjetaSimulacion(int n, InfoSimulacion info) => Container(
    key: Key('sim-tarjeta-${info.id}'),
    decoration: _tarjeta(),
    clipBehavior: Clip.antiAlias,
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _abrir(info),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: acento.withValues(alpha: .14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      info.id == 'desvios'
                          ? Icons.alt_route_rounded
                          : Icons.traffic_rounded,
                      color: acento,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Simulación $n',
                          style: TextStyle(fontSize: 11, color: subdued),
                        ),
                        Text(
                          info.titulo,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                info.pregunta,
                style: TextStyle(
                  fontSize: 13,
                  color: acento,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                info.descripcion,
                style: TextStyle(fontSize: 12, color: subdued, height: 1.4),
              ),
              const SizedBox(height: 10),
              FutureBuilder<SimulacionFija>(
                future: _cargar(info),
                builder: (context, s) {
                  if (s.hasError) {
                    return Text(
                      'No se pudo leer la simulación.',
                      style: TextStyle(fontSize: 12, color: colorError),
                    );
                  }
                  final sim = s.data;
                  if (sim == null) {
                    return const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    );
                  }
                  return _resumenTarjeta(sim);
                },
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  key: Key('sim-abrir-${info.id}'),
                  onPressed: () => _abrir(info),
                  style: FilledButton.styleFrom(
                    backgroundColor: acento,
                    foregroundColor: sobreAcento,
                  ),
                  icon: const Icon(Icons.play_arrow_rounded, size: 20),
                  label: const Text('Ver simulación'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _resumenTarjeta(SimulacionFija sim) {
    final (_, ref) = sim.referencia;
    final (_, via) = sim.conVia;
    Widget dato(Color c, String nombre, int? s) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          '$nombre: ${s == null ? 'queda en un taco' : formatoMinutos(s)}',
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ],
    );
    final ahorro = sim.ahorroS;
    return Wrap(
      spacing: 14,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        dato(colorReferencia, ref.nombre, ref.duracion),
        dato(colorVia, via.nombre, via.duracion),
        if (ahorro != null && ahorro > 0)
          Text(
            'Vía ahorra ${formatoMinutos(ahorro)}',
            style: TextStyle(
              fontSize: 12,
              color: paleta.verde,
              fontWeight: FontWeight.w700,
            ),
          ),
      ],
    );
  }

  void _abrir(InfoSimulacion info) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => ReproductorSimulacionPage(
        info: info,
        simulacion: _cargar(info),
        constructorMapa: widget.constructorMapa,
      ),
    ),
  );
}

/// Reproductor de una simulación fija.
class ReproductorSimulacionPage extends StatefulWidget {
  const ReproductorSimulacionPage({
    super.key,
    required this.info,
    required this.simulacion,
    this.constructorMapa,
    this.reproducirAlAbrir = true,
  });
  final InfoSimulacion info;
  final Future<SimulacionFija> simulacion;
  final ConstructorMapaSimulacion? constructorMapa;

  /// Si parte reproduciendo apenas carga (las pruebas lo apagan).
  final bool reproducirAlAbrir;

  @override
  State<ReproductorSimulacionPage> createState() =>
      ReproductorSimulacionPageState();
}

class ReproductorSimulacionPageState extends State<ReproductorSimulacionPage>
    with SingleTickerProviderStateMixin {
  SimulacionFija? sim;
  Object? error;

  /// Segundos desde que salen los autos.
  double t = 0;
  double velocidad = 10;
  bool reproduciendo = false;

  /// Corrida cuya congestión y semáforos se ven («semaforos» tiene dos).
  int mundoVisible = 0;

  /// Auto que sigue la cámara (índice en [SimulacionFija.autos]); null = ver
  /// todo el recorrido.
  int? siguiendo;
  bool panelAbierto = true;

  final control = ControlMapaSimulacion();
  late final Ticker _ticker;
  Duration _ultimo = Duration.zero;
  DateTime _ultimoSeguir = DateTime(2000);

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_avanzar);
    widget.simulacion.then(
      (s) {
        if (!mounted) return;
        setState(() {
          sim = s;
          mundoVisible = s.mundos.length - 1; // la corrida con Vía
        });
        if (widget.reproducirAlAbrir) reproducir();
      },
      onError: (Object e) {
        if (mounted) setState(() => error = e);
      },
    );
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _avanzar(Duration ahora) {
    final s = sim;
    if (s == null) return;
    final dt = (ahora - _ultimo).inMicroseconds / 1e6;
    _ultimo = ahora;
    if (!reproduciendo || dt <= 0 || dt > 0.5) return;
    setState(() {
      t = math.min(s.duracionS.toDouble(), t + dt * velocidad);
      if (t >= s.duracionS) {
        reproduciendo = false;
        _ticker.stop();
      }
    });
    _seguirCamara();
  }

  void reproducir() {
    final s = sim;
    if (s == null) return;
    setState(() {
      if (t >= s.duracionS) t = 0;
      reproduciendo = true;
    });
    _ultimo = Duration.zero;
    if (!_ticker.isActive) _ticker.start();
  }

  void pausar() {
    setState(() => reproduciendo = false);
    _ticker.stop();
  }

  void irA(double segundo) {
    final s = sim;
    if (s == null) return;
    setState(() => t = segundo.clamp(0, s.duracionS.toDouble()));
    _seguirCamara(forzar: true);
  }

  void reiniciar() {
    irA(0);
    reproducir();
  }

  void cambiarSeguir(int? i) {
    setState(() => siguiendo = siguiendo == i ? null : i);
    if (siguiendo == null) {
      control.encuadrar(sim?.encuadre ?? const []);
    } else {
      _seguirCamara(forzar: true);
    }
  }

  void _seguirCamara({bool forzar = false}) {
    final s = sim, i = siguiendo;
    if (s == null || i == null) return;
    final ahora = DateTime.now();
    if (!forzar && ahora.difference(_ultimoSeguir).inMilliseconds < 120) return;
    _ultimoSeguir = ahora;
    final p = s.autos[i].$2.posicion(t);
    if (p != null) control.seguir(p);
  }

  bool get _web => MediaQuery.sizeOf(context).width >= _anchoWeb;

  // --------------------------------------------------------------- escena
  String? _claveCalles;
  List<LineaEscena> _calles = const [];
  String? _claveRutas;
  List<LineaEscena> _rutas = const [];

  EscenaSimulacion _escena(
    SimulacionFija s, {
    required double margenIzq,
    required double margenAbajo,
  }) {
    final mundo = s.mundos[mundoVisible];
    final muestra = mundo.muestra(t);
    final claveCalles = '${paleta.modo.name}|$mundoVisible|$muestra';
    if (claveCalles != _claveCalles) {
      _claveCalles = claveCalles;
      final niveles = mundo.nivelesEn(t);
      final colores = {
        '0': (PaletaVia.hex(paleta.verde), .3),
        '1': (PaletaVia.hex(paleta.verde), .85),
        '2': (PaletaVia.hex(paleta.ambar), .95),
        '3': (PaletaVia.hex(paleta.rojo), 1.0),
      };
      _calles = [
        for (var i = 0; i < s.calles.length; i++)
          if (i < niveles.length)
            LineaEscena(
              s.calles[i].forma,
              colores[niveles[i]]!.$1,
              opacidad: colores[niveles[i]]!.$2,
            ),
      ];
    }
    final autos = s.autos;
    final indices = [for (final (_, a) in autos) a.indiceRuta(t)];
    final claveRutas = '${paleta.modo.name}|${indices.join(',')}';
    if (claveRutas != _claveRutas) {
      _claveRutas = claveRutas;
      _rutas = [
        for (final (i, (_, a)) in autos.indexed) ...[
          // Rutas que el auto dejó por un desvío, apenas marcadas.
          for (var j = 0; j < indices[i]; j++)
            LineaEscena(
              a.rutas[j].trazado,
              PaletaVia.hex(paleta.sinDato),
              ancho: 7,
              opacidad: .22,
            ),
          LineaEscena(
            a.rutas[indices[i]].trazado,
            PaletaVia.hex(i == autos.length - 1 ? colorVia : colorReferencia),
            ancho: i == autos.length - 1 ? 13 : 10,
            opacidad: i == autos.length - 1 ? .38 : .30,
          ),
        ],
      ];
    }
    // El próximo semáforo de cada auto, más grande (solo en la de semáforos:
    // en la de desvíos hay semáforos de varias rutas).
    final proximos = {
      if (s.mundos.any((m) => m.adaptativo))
        for (final (m, a) in autos)
          if (m == mundo) m.proximoSemaforo(a, t)?.id,
    };
    final semaforos = [
      for (final sem in mundo.semaforos)
        PuntoEscena(
          sem.punto,
          PaletaVia.hex(colorSemaforo(sem.color(t))),
          radio: proximos.contains(sem.id) ? 8 : 5,
          anchoBorde: proximos.contains(sem.id) ? 2.5 : 1.5,
        ),
    ];
    final marcas = [
      PuntoEscena(
        s.origen.punto,
        '#FFFFFF',
        radio: 10,
        borde: PaletaVia.hex(acento),
        anchoBorde: 3,
        etiqueta: 'A',
      ),
      PuntoEscena(
        s.destino.punto,
        '#FFFFFF',
        radio: 10,
        borde: PaletaVia.hex(acento),
        anchoBorde: 3,
        etiqueta: 'B',
      ),
      for (final (i, e) in s.eventos.indexed)
        if (e.k <= t)
          PuntoEscena(
            e.punto,
            '#FFFFFF',
            radio: 8,
            borde: PaletaVia.hex(colorVia),
            anchoBorde: 2.5,
            etiqueta: '${i + 1}',
          ),
    ];
    final puntosAutos = <PuntoEscena>[
      for (final (i, (_, a)) in autos.indexed)
        if (a.posicion(t) case final p?)
          PuntoEscena(
            p,
            PaletaVia.hex(i == autos.length - 1 ? colorVia : colorReferencia),
            radio: 8,
            borde: paleta.modo == ModoTema.oscuro ? '#0B1220' : '#FFFFFF',
            anchoBorde: 2.5,
            etiqueta: i == autos.length - 1 ? 'Vía' : _etiquetaCorta(a),
            etiquetaAbajo: i != autos.length - 1,
          ),
    ];
    return EscenaSimulacion(
      control: control,
      paleta: _paletaMapa,
      encuadre: s.encuadre,
      calles: _calles,
      versionCalles: claveCalles,
      rutas: _rutas,
      versionRutas: claveRutas,
      semaforos: semaforos,
      autos: puntosAutos,
      marcas: marcas,
      margenIzquierdo: margenIzq,
      margenInferior: margenAbajo,
    );
  }

  String _etiquetaCorta(AutoGrabado a) =>
      a.id == 'sin_via' ? 'Sin Vía' : (a.id == 'fijo' ? 'Fijo' : a.nombre);

  // --------------------------------------------------------------- vista
  @override
  Widget build(BuildContext context) {
    final s = sim;
    return Scaffold(
      key: const Key('reproductor-simulacion'),
      body: s == null
          ? _cargando()
          : LayoutBuilder(
              builder: (context, c) => c.maxWidth >= _anchoWeb
                  ? _vistaWeb(s, c)
                  : _vistaCelular(s, c),
            ),
    );
  }

  Widget _cargando() => SafeArea(
    child: Column(
      children: [
        Align(alignment: Alignment.centerLeft, child: _botonVolver()),
        Expanded(
          child: Center(
            child: error != null
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'No se pudo leer la simulación: $error',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colorError),
                    ),
                  )
                : const CircularProgressIndicator(),
          ),
        ),
      ],
    ),
  );

  Widget _mapa(EscenaSimulacion e) =>
      (widget.constructorMapa ?? MapaSimulacion.new)(e);

  Widget _botonVolver() => Material(
    color: surface,
    shape: CircleBorder(side: BorderSide(color: borde)),
    child: IconButton(
      key: const Key('sim-volver'),
      tooltip: 'Volver',
      onPressed: () => Navigator.maybePop(context),
      icon: Icon(Icons.arrow_back_rounded, color: textoPrincipal, size: 22),
    ),
  );

  Widget _vistaWeb(SimulacionFija s, BoxConstraints c) {
    return Stack(
      key: const Key('sim-vista-web'),
      fit: StackFit.expand,
      children: [
        _mapa(_escena(s, margenIzq: _anchoColumna + 16, margenAbajo: 0)),
        Positioned(
          top: 16,
          left: 16,
          width: _anchoColumna,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: math.max(200, c.maxHeight - 32),
            ),
            child: PointerInterceptor(
              child: Container(
                decoration: _tarjeta(),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          _botonVolver(),
                          const SizedBox(width: 10),
                          Expanded(child: _titulo(s)),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ..._secciones(s),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: 16,
          bottom: 40,
          child: PointerInterceptor(child: _leyenda()),
        ),
      ],
    );
  }

  Widget _vistaCelular(SimulacionFija s, BoxConstraints c) {
    final altoPanel = panelAbierto ? c.maxHeight * .5 : 0.0;
    return Stack(
      key: const Key('sim-vista-celular'),
      fit: StackFit.expand,
      children: [
        _mapa(_escena(s, margenIzq: 0, margenAbajo: altoPanel)),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _botonVolver(),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: _tarjeta(),
                      child: _titulo(s, compacto: true),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          left: 10,
          right: 10,
          bottom: 10,
          child: SafeArea(
            top: false,
            child: Container(
              decoration: _tarjeta(),
              constraints: BoxConstraints(
                maxHeight: math.max(160, c.maxHeight * .52),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: IconButton(
                        key: const Key('sim-panel'),
                        tooltip: panelAbierto ? 'Achicar panel' : 'Ver detalle',
                        visualDensity: VisualDensity.compact,
                        onPressed: () =>
                            setState(() => panelAbierto = !panelAbierto),
                        icon: Icon(
                          panelAbierto
                              ? Icons.keyboard_arrow_down_rounded
                              : Icons.keyboard_arrow_up_rounded,
                          color: subdued,
                        ),
                      ),
                    ),
                    if (panelAbierto) ..._secciones(s) else _controles(s),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _titulo(SimulacionFija s, {bool compacto = false}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        s.titulo,
        maxLines: compacto ? 1 : 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: compacto ? 13 : 15,
          fontWeight: FontWeight.w700,
        ),
      ),
      Text(
        '${s.origen.nombre} → ${s.destino.nombre}',
        maxLines: compacto ? 1 : 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 11, color: subdued),
      ),
    ],
  );

  List<Widget> _secciones(SimulacionFija s) => [
    _controles(s),
    const SizedBox(height: 10),
    if (s.mundos.length > 1) ...[_selectorMundo(s), const SizedBox(height: 10)],
    _autosPanel(s),
    const SizedBox(height: 10),
    if (s.id == 'desvios' || s.eventos.isNotEmpty)
      _panelDesvios(s)
    else
      _panelSemaforos(s),
    if (_resultado(s) case final r?) ...[const SizedBox(height: 10), r],
    const SizedBox(height: 10),
    if (!_web) ...[_leyenda(plana: true), const SizedBox(height: 8)],
    if (s.nota.isNotEmpty) ...[
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 14, color: subdued),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              s.nota,
              key: const Key('sim-nota'),
              style: TextStyle(fontSize: 10.5, color: subdued, height: 1.35),
            ),
          ),
        ],
      ),
      const SizedBox(height: 6),
    ],
    Text(
      '${s.perfil} · ${s.control}. ${s.fuente}',
      style: TextStyle(fontSize: 9.5, color: subdued, height: 1.35),
    ),
  ];

  Widget _controles(SimulacionFija s) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          IconButton.filled(
            key: const Key('sim-play'),
            tooltip: reproduciendo ? 'Pausar' : 'Reproducir',
            onPressed: reproduciendo ? pausar : reproducir,
            style: IconButton.styleFrom(
              backgroundColor: acento,
              foregroundColor: sobreAcento,
            ),
            icon: Icon(
              reproduciendo ? Icons.pause_rounded : Icons.play_arrow_rounded,
            ),
          ),
          IconButton(
            key: const Key('sim-reiniciar'),
            tooltip: 'Desde el inicio',
            onPressed: reiniciar,
            icon: Icon(Icons.replay_rounded, color: subdued),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${formatoReloj(t)} / ${formatoReloj(s.duracionS)}',
                  key: const Key('sim-reloj'),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  'Minuto ${((s.inicioSimS + t) / 60).floor()} de la hora simulada',
                  style: TextStyle(fontSize: 10, color: subdued),
                ),
              ],
            ),
          ),
          PopupMenuButton<double>(
            key: const Key('sim-velocidad'),
            tooltip: 'Velocidad',
            initialValue: velocidad,
            onSelected: (v) => setState(() => velocidad = v),
            itemBuilder: (_) => [
              for (final v in velocidadesReproduccion)
                PopupMenuItem(value: v, child: Text('${v.round()}x')),
            ],
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: elevada,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.speed_rounded, size: 16, color: acento),
                  const SizedBox(width: 4),
                  Text(
                    '${velocidad.round()}x',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      SliderTheme(
        data: SliderTheme.of(context).copyWith(
          trackHeight: 3,
          overlayShape: SliderComponentShape.noOverlay,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          child: Slider(
            key: const Key('sim-slider'),
            value: t.clamp(0, s.duracionS.toDouble()),
            max: s.duracionS.toDouble(),
            onChanged: (v) => irA(v),
          ),
        ),
      ),
    ],
  );

  Widget _selectorMundo(SimulacionFija s) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Congestión y semáforos en el mapa',
        style: TextStyle(fontSize: 11, color: subdued),
      ),
      const SizedBox(height: 4),
      SegmentedButton<int>(
        key: const Key('sim-mundo'),
        showSelectedIcon: false,
        style: SegmentedButton.styleFrom(
          visualDensity: VisualDensity.compact,
          textStyle: const TextStyle(fontSize: 12),
        ),
        segments: [
          for (final (i, m) in s.mundos.indexed)
            ButtonSegment(value: i, label: Text(_nombreMundo(m))),
        ],
        selected: {mundoVisible},
        onSelectionChanged: (v) => setState(() => mundoVisible = v.first),
      ),
    ],
  );

  String _nombreMundo(MundoSimulado m) =>
      m.adaptativo ? 'Semáforos de Vía' : 'Programa fijo';

  Widget _autosPanel(SimulacionFija s) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, (_, a)) in s.autos.indexed)
        _filaAuto(i, a, i == s.autos.length - 1 ? colorVia : colorReferencia),
    ],
  );

  Widget _filaAuto(int i, AutoGrabado a, Color color) {
    final String estado;
    if (!a.salio(t)) {
      estado = 'Por salir';
    } else if (a.llego(t)) {
      estado = 'Llegó a destino';
    } else {
      final v = a.velocidad(t);
      final calle = a.calle(t);
      final detenido = a.detenidoDesde(t);
      estado = v == 0 && detenido >= 3
          ? 'Detenido hace ${formatoReloj(detenido)}${calle != null ? ' en $calle' : ''}'
          : '$v km/h${calle != null ? ' por $calle' : ''}';
    }
    final seguido = siguiendo == i;
    return InkWell(
      key: Key('sim-auto-${a.id}'),
      borderRadius: BorderRadius.circular(10),
      onTap: () => cambiarSeguir(i),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
        child: Row(
          children: [
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: borde, width: 1.5),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    a.nombre,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    estado,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: subdued),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatoReloj(a.transcurrido(t)),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: a.llego(t) ? paleta.verde : textoPrincipal,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  '${formatoReloj(a.detenidoHasta(t))} detenido',
                  style: TextStyle(fontSize: 10, color: subdued),
                ),
              ],
            ),
            const SizedBox(width: 4),
            Icon(
              seguido
                  ? Icons.my_location_rounded
                  : Icons.location_searching_rounded,
              size: 18,
              color: seguido ? acento : subdued,
            ),
          ],
        ),
      ),
    );
  }

  Widget _panelDesvios(SimulacionFija s) {
    final ultimo = s.ultimoDesvio(t);
    final indice = ultimo == null ? -1 : s.eventos.indexOf(ultimo);
    final reciente = ultimo != null && t - ultimo.k < 60;
    final ruta0 = s.autos.first.$2.rutas.first;
    return Container(
      key: const Key('sim-desvios'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: reciente ? acento.withValues(alpha: .12) : elevada,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: reciente ? acento : borde),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.alt_route_rounded, size: 18, color: acento),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  ultimo == null
                      ? 'Los dos salen por la ruta habitual'
                      : 'Desvío ${indice + 1} de ${s.eventos.length} · a los ${formatoReloj(ultimo.k)}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            ultimo == null
                ? 'La ruta más rápida con las calles vacías (${_km(ruta0.km)}). '
                      'Vía revisa la congestión cada minuto y se desvía si '
                      'encuentra una ruta que ahorra al menos un minuto.'
                : textoDesvio(ultimo),
            style: const TextStyle(fontSize: 12, height: 1.4),
          ),
          if (s.eventos.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (i, e) in s.eventos.indexed)
                  ActionChip(
                    key: Key('sim-evento-$i'),
                    visualDensity: VisualDensity.compact,
                    avatar: Text(
                      '${i + 1}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: acento,
                      ),
                    ),
                    label: Text(
                      formatoReloj(e.k),
                      style: const TextStyle(fontSize: 11),
                    ),
                    onPressed: () => irA(math.max(0, e.k - 5).toDouble()),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _panelSemaforos(SimulacionFija s) => Container(
    key: const Key('sim-semaforos'),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: elevada,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: borde),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.traffic_rounded, size: 18, color: acento),
            const SizedBox(width: 6),
            const Expanded(
              child: Text(
                'Próximo semáforo de cada auto',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        for (final (i, (m, a)) in s.autos.indexed) ...[
          const SizedBox(height: 8),
          _proximoSemaforo(
            m,
            a,
            i == s.autos.length - 1 ? colorVia : colorReferencia,
          ),
        ],
      ],
    ),
  );

  Widget _proximoSemaforo(MundoSimulado m, AutoGrabado a, Color color) {
    final sem = m.proximoSemaforo(a, t);
    final List<Widget> detalle;
    if (sem == null) {
      detalle = [
        Text(
          a.llego(t)
              ? 'Llegó: ya no tiene semáforos por delante.'
              : 'Sin semáforos por delante.',
          style: TextStyle(fontSize: 11, color: subdued),
        ),
      ];
    } else {
      final c = sem.color(t);
      final cambio = sem.segundosParaCambio(t);
      final cola = sem.cola(t);
      final dist = math.max(0, sem.distM - a.recorrido(t)).round();
      final decisiones = m.decisionesRecientes(sem.id, t, n: 2);
      detalle = [
        Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: colorSemaforo(c),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '${sem.nombre} · a $dist m',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          '${nombreColor(c)[0].toUpperCase()}${nombreColor(c).substring(1)}'
          '${!m.adaptativo && cambio != null ? ' · cambia en $cambio s' : ''}'
          '${cola != null ? ' · cola en ${sem.calle.isEmpty ? 'la ruta' : sem.calle}: ${cola.ruta}, en ${cola.nombreOtra.isEmpty ? 'la transversal' : cola.nombreOtra}: ${cola.otra}' : ''}',
          style: TextStyle(fontSize: 11, color: subdued),
        ),
        const SizedBox(height: 3),
        if (m.adaptativo)
          if (decisiones.isEmpty)
            Text(
              'Decide cada 5 s según las colas de cada acceso.',
              style: TextStyle(fontSize: 11.5, color: acento),
            )
          else
            for (final d in decisiones)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '${t - d.k < 1 ? 'Ahora' : 'Hace ${(t - d.k).round()} s'}: ${textoDecision(d, sem.calle)}',
                  style: TextStyle(fontSize: 11.5, color: acento, height: 1.35),
                ),
              )
        else
          Text(
            'Programa fijo: el ciclo se repite igual aunque crezca la cola.',
            style: TextStyle(fontSize: 11.5, color: subdued),
          ),
      ];
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Container(
            width: 4,
            height: 46,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                a.nombre,
                style: TextStyle(
                  fontSize: 11,
                  color: subdued,
                  fontWeight: FontWeight.w700,
                ),
              ),
              ...detalle,
            ],
          ),
        ),
      ],
    );
  }

  /// Resultado, cuando el primero llega.
  Widget? _resultado(SimulacionFija s) {
    final (_, ref) = s.referencia;
    final (_, via) = s.conVia;
    final llegoRef = ref.llego(t), llegoVia = via.llego(t);
    if (!llegoRef && !llegoVia) return null;
    final String texto;
    final ahorro = s.ahorroS;
    if (llegoRef && llegoVia && ahorro != null) {
      final pct = (100 * ahorro / ref.duracion!).round();
      texto = ahorro > 0
          ? '${via.nombre} llegó ${formatoMinutos(ahorro)} antes ($pct % menos): '
                '${formatoMinutos(via.duracion!)} contra ${formatoMinutos(ref.duracion!)}. '
                'Estuvo detenido ${formatoMinutos(via.detenidoS)} contra ${formatoMinutos(ref.detenidoS)}.'
          : '${via.nombre} no ganó tiempo en este recorrido: '
                '${formatoMinutos(via.duracion!)} contra ${formatoMinutos(ref.duracion!)}.';
    } else if (llegoVia) {
      final detenido = ref.detenidoDesde(t);
      final falta = ref.kmRestantes;
      texto =
          '${via.nombre} ya llegó en ${formatoMinutos(via.duracion ?? 0)}. '
          '${ref.nombre} ${detenido >= 60 ? 'sigue detenido en el taco hace ${formatoMinutos(detenido)}' : 'sigue en camino'}'
          '${falta != null && t >= s.duracionS - 1 ? ' y al final de la grabación le faltaban ${_km(falta)}' : ''}.';
    } else {
      texto =
          '${ref.nombre} llegó en ${formatoMinutos(ref.duracion ?? 0)}; '
          '${via.nombre} sigue en camino.';
    }
    return Container(
      key: const Key('sim-resultado'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: paleta.verde.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: paleta.verde.withValues(alpha: .6)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.flag_rounded, size: 18, color: paleta.verde),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              texto,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _leyenda({bool plana = false}) {
    Widget item(Color c, String t) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 4,
          decoration: BoxDecoration(
            color: c,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 4),
        Text(t, style: TextStyle(fontSize: 10.5, color: subdued)),
      ],
    );
    final items = Wrap(
      spacing: 10,
      runSpacing: 4,
      children: [
        item(paleta.verde, 'Fluido'),
        item(paleta.ambar, 'Moderado'),
        item(paleta.rojo, 'Congestionado'),
      ],
    );
    if (plana) return items;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: _tarjeta(),
      child: items,
    );
  }
}
