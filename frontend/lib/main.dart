// Pantalla principal de «Vía»: vista de conducción con semáforo y controles de
// recorrido.
//
// El fondo es un mapa 3D low poly navegable (lib/mapa_low_poly.dart): se mueve,
// acerca, gira e inclina con los dedos, dibuja la ruta elegida con sus
// semáforos y sigue al usuario (o al vehículo simulado) durante el recorrido.
// La cámara va detrás del usuario mirando hacia donde avanza. Al mover el mapa
// la cámara deja de seguir; el botón de recentrar la devuelve.
//
// Al abrir la app por primera vez se pregunta cómo compartir la ubicación:
// exacta o aproximada dentro de un rango (lib/permiso_ubicacion.dart). La
// elección se guarda y se cambia tocando el indicador del encabezado.
//
// La pantalla funciona en tres modos según de dónde salen los datos. Todo lo
// que no es demo viene del backend Go (lib/via_api.dart y lib/rutas_osm.dart):
// - Demo: semáforo, rutas y distancias simuladas dentro de la app.
// - Viaje simulado: un vehículo de la simulación recorre un destino de
//   demostración y el panel muestra sus semáforos.
// - Viaje GPS: el usuario elige una ruta real (lib/proponer_ruta.dart) y la app
//   envía la ubicación del celular (lib/ubicacion.dart); el backend responde
//   el próximo semáforo. Sin permiso de ubicación se recorre en demo.
// - Viaje simulado libre: con «Simular recorrido» activado, la ruta propuesta
//   la hace un vehículo de la simulación de A a B (dentro de Las Condes y
//   Providencia), para mostrar la app sin moverse.
//
// Antes de un recorrido simulado, «Ajustes de simulación» elige la velocidad
// (1x, 3x, 5x) y el horario (valle, punta mañana, punta tarde). Durante el
// recorrido quedan fijos.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import 'hora_salida.dart';
import 'mapa_low_poly.dart';
import 'permiso_ubicacion.dart';
import 'proponer_ruta.dart';
import 'rutas_osm.dart';
import 'ubicacion.dart';
import 'via_api.dart';

/// Paleta compartida: amarillo de acento, fondo de tarjetas y texto secundario.
const yellow = Color(0xFFF5CB45);
const surface = Color(0xF01C2027);
const subdued = Color(0xFFB1B6C0);

/// Horario que se puede elegir para la simulación y el perfil de demanda que
/// usa. La punta mañana usa los datos de la punta tarde: la demanda de la
/// mañana no está validada (docs/datos/14-depuracion-y-validacion-tomtom.md,
/// sección 9).
class HorarioSimulacion {
  const HorarioSimulacion(this.id, this.nombre, this.perfil, {this.nota = ''});
  final String id;
  final String nombre;
  final String perfil;
  final String nota;
}

const horariosSimulacion = [
  HorarioSimulacion('valle', 'Valle', 'eod_valle'),
  HorarioSimulacion(
    'punta_manana',
    'Punta mañana',
    'eod_punta_tarde',
    nota: 'Usa los datos de punta tarde',
  ),
  HorarioSimulacion('punta_tarde', 'Punta tarde', 'eod_punta_tarde'),
];

/// Velocidades que se ofrecen para la simulación (veces el tiempo real).
const velocidadesSimulacion = [1.0, 3.0, 5.0];

/// Punto de entrada de la app.
void main() => runApp(const MyApp());

/// Raíz de la app: tema oscuro Material 3 con acento amarillo y la pantalla
/// de conducción como inicio.
class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Vía · Conducción',
    theme: ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xFF0C0E12),
      colorScheme: ColorScheme.fromSeed(
        seedColor: yellow,
        brightness: Brightness.dark,
        primary: yellow,
        surface: surface,
      ),
      fontFamily: 'Segoe UI',
    ),
    // Todas las pantallas y paneles (Proponer ruta, Ajustes de simulación,
    // ubicación) se abren dentro del marco de teléfono.
    builder: (context, child) => MarcoTelefono(child: child!),
    home: const MobilityPage(),
  );
}

/// Marco con forma de teléfono para pantallas anchas (Chrome de escritorio):
/// hasta 430 px de ancho y 900 de alto, centrado y con bordes redondeados. Va
/// alrededor del navegador de la app, así que las pantallas que se abren
/// encima (rutas, hojas inferiores, avisos) quedan dentro del marco y no
/// ocupan toda la ventana. En un celular no hace nada.
class MarcoTelefono extends StatelessWidget {
  const MarcoTelefono({super.key, required this.child});
  final Widget child;

  static const anchoMaximo = 430.0;
  static const altoMaximo = 900.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, ventana) {
      if (ventana.maxWidth <= 500) return child;
      final ancho = math.min(ventana.maxWidth, anchoMaximo);
      final alto = math.max(1.0, math.min(ventana.maxHeight - 32, altoMaximo));
      return ColoredBox(
        color: const Color(0xFF0C0E12),
        child: Center(
          child: SizedBox(
            key: const Key('marco-telefono'),
            width: ancho,
            height: alto,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(size: Size(ancho, alto)),
                child: child,
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// Pantalla de conducción. Los clientes se pueden inyectar para las pruebas;
/// si son null se usan los servicios reales.
class MobilityPage extends StatefulWidget {
  const MobilityPage({
    super.key,
    this.api,
    this.buscador,
    this.enrutador,
    this.ubicacion,
    this.constructorMapa,
    this.recorridosDemo = false,
  });

  /// Si los recorridos de demostración parten activados. Por defecto la
  /// pantalla abre limpia y se activan en «Configuración».
  final bool recorridosDemo;

  /// Cliente del backend; null usa la URL configurada (API_URL).
  final ViaApi? api;

  /// Búsqueda de lugares y rutas (también vía backend); null usa API_URL.
  final BuscadorLugares? buscador;
  final Enrutador? enrutador;

  /// Fuente de ubicación para los viajes GPS; null usa el GPS del celular.
  final FuenteUbicacion? ubicacion;

  /// Mapa de la pantalla principal y de «Proponer ruta»; null usa el mapa 3D
  /// low poly (MapLibre).
  final ConstructorMapa? constructorMapa;
  @override
  State<MobilityPage> createState() => _MobilityPageState();
}

class _MobilityPageState extends State<MobilityPage> {
  // --- Estado de la interfaz y del modo demo -------------------------------
  // route: valor del selector de recorrido.
  // phase/seconds: ciclo local del semáforo (0 verde, 1 amarillo, 2 rojo).
  int route = 0, phase = 0, seconds = 24;
  bool navigating = false;
  late final Timer timer;

  // --- Viajes en vivo (backend) -------------------------------------------
  late final ViaApi api = widget.api ?? ViaApi();
  List<Destino>?
  destinos; // null = simulación no disponible → sin destinos demo
  EstadoViaje? viaje;
  bool consultando = false;

  // --- Ubicación del usuario ---------------------------------------------------
  // La ubicación se sigue mientras la app está abierta (para el mapa) y solo se
  // envía al backend durante un viaje GPS.
  late final FuenteUbicacion gps = widget.ubicacion ?? FuenteGps();
  PreferenciaUbicacion? preferencia; // null = el usuario aún no elige
  ResultadoPermiso? permiso; // respuesta del sistema al último pedido
  StreamSubscription<Posicion>? _ubicaciones;
  Posicion? miUbicacion; // ya ajustada al rango si es aproximada
  bool _enviandoUbicacion = false;
  Posicion? _ubicacionPendiente; // la última que llegó mientras se enviaba otra
  int _intentoViaje = 0; // identifica el último «Iniciar recorrido» en vivo
  bool get enVivo => viaje != null;

  // --- Mapa -------------------------------------------------------------------
  final mapa = ControlMapa();

  /// La cámara sigue al usuario hasta que este mueve el mapa con los dedos.
  bool siguiendo = true;
  ProximoSemaforo? get semaforoVivo => viaje?.semaforo;

  // --- Rutas propuestas por el usuario (OpenStreetMap, vía backend) ---------
  // Usan valores del selector desde [primeraPropuesta] para no chocar con los
  // índices de la simulación. Se recorren con el GPS del celular.
  static const primeraPropuesta = 100;
  final propuestas = <RutaPropuesta>[];
  RutaPropuesta? get propuesta =>
      route >= primeraPropuesta ? propuestas[route - primeraPropuesta] : null;

  /// Con «Simular recorrido», la ruta propuesta la recorre un vehículo de la
  /// simulación en vez del GPS del celular.
  bool simularPropuesta = false;

  /// Recorridos de demostración (destinos de la simulación o, sin backend, los
  /// dos recorridos fijos). Se activan en «Configuración»; apagados, la
  /// pantalla abre limpia y el panel de recorrido solo aparece con una ruta
  /// del usuario.
  late bool recorridosDemo = widget.recorridosDemo;

  /// Hay panel de recorrido: con los recorridos de demostración, con alguna
  /// ruta del usuario o durante un recorrido.
  bool get hayPanelRecorrido =>
      recorridosDemo || propuestas.isNotEmpty || navigating;

  /// El semáforo y la indicación de la ruta se muestran con los recorridos de
  /// demostración o durante un recorrido; al abrir la app no.
  bool get muestraGuia => recorridosDemo || navigating;

  /// Camino que sigue el vehículo en un viaje simulado libre, tal como lo
  /// calculó la simulación (puede diferir un poco de la ruta propuesta).
  RutaPropuesta? recorridoSimulado;

  // --- Destino tocado en el mapa principal -----------------------------------
  // Al tocar el mapa (sin recorrido en curso) el punto pasa a ser el destino y
  // se piden rutas al backend, que agrega desvíos por calles paralelas, las
  // ordena con los tiempos de la simulación para la hora del viaje y marca la
  // que evita más tráfico. La elegida pasa al selector como una ruta propuesta.
  // La hora del viaje es la del teléfono salvo que el usuario elija otra con
  // «Salir ahora ▾» (salir o llegar a una hora); vuelve a «ahora» al cerrar.
  HoraViaje horaViaje = const HoraViaje.ahora();
  late final buscadorMapa = widget.buscador ?? BuscadorLugares();
  late final enrutadorMapa = widget.enrutador ?? Enrutador();
  Lugar? destinoMapa; // null = no se está eligiendo un destino en el mapa
  List<RutaPropuesta> alternativasMapa = const [];
  int alternativaElegida = 0;
  bool calculandoAlternativas = false;
  String? avisoAlternativas;
  int _versionAlternativas = 0; // descarta respuestas ya reemplazadas
  bool get eligiendoAlternativa => destinoMapa != null;

  // --- Capas del mapa (menú desplegable de abajo) -----------------------------
  // El botón de capas (abajo a la izquierda) despliega un panel con tres
  // interruptores. Todas parten encendidas, como funcionaba la app antes.

  /// Rutas alternativas al elegir un destino; apagada, solo la recomendada.
  bool capaAlternativas = true;

  /// Ruta elegida coloreada por congestión, con su leyenda.
  bool capaCongestion = true;

  /// Panel «Próximo semáforo» y semáforos de la ruta en el mapa.
  bool capaSemaforos = true;

  /// El panel «Capas del mapa» está abierto (reemplaza al panel de abajo).
  bool capasAbiertas = false;

  int get capasActivas =>
      [capaAlternativas, capaCongestion, capaSemaforos].where((c) => c).length;

  /// Alternativas que se muestran: todas, o solo la recomendada si la capa
  /// «Recorridos alternativos» está apagada.
  List<RutaPropuesta> get alternativasVisibles {
    if (capaAlternativas || alternativasMapa.length <= 1) {
      return alternativasMapa;
    }
    return [
      alternativasMapa.firstWhere(
        (a) => a.recomendada,
        orElse: () => alternativasMapa.first,
      ),
    ];
  }

  /// Índice de la alternativa elegida dentro de [alternativasVisibles].
  int get elegidaVisible =>
      alternativaElegida < alternativasVisibles.length ? alternativaElegida : 0;

  // --- Búsqueda de destino (la lupa se expande en una barra) -------------------
  bool buscando = false;
  final textoBusqueda = TextEditingController();
  List<Lugar> resultadosBusqueda = const [];
  bool buscandoLugares = false;
  String? avisoBusqueda;
  Timer? _esperaBusqueda;
  int _versionBusqueda = 0; // descarta respuestas de búsquedas ya reemplazadas

  // --- Ajustes de la simulación (velocidad y horario) ------------------------
  /// null = la simulación no responde: el panel no se muestra.
  AjustesSimulacion? ajustesSim;

  /// Horario elegido en el panel. Se guarda aparte del perfil porque punta
  /// mañana y punta tarde usan el mismo.
  String horarioElegido = 'punta_tarde';

  /// true desde que se pide un cambio de horario hasta que la simulación
  /// termina de reiniciarse.
  bool reiniciandoSim = false;

  /// Avisa al panel abierto que cambiaron los ajustes, para que se redibuje.
  final ajustesCambiaron = ValueNotifier<int>(0);

  HorarioSimulacion get horarioActual =>
      horariosSimulacion.firstWhere((h) => h.id == horarioElegido);

  /// El próximo recorrido corre en la simulación: un destino de demostración o
  /// una ruta propuesta con «Simular recorrido».
  bool get proximoSimulado =>
      destinoSimulado != null || (propuesta != null && simularPropuesta);

  /// Destino de la simulación elegido en el selector, si lo hay.
  Destino? get destinoSimulado =>
      recorridosDemo &&
          propuesta == null &&
          destinos != null &&
          route < destinos!.length
      ? destinos![route]
      : null;

  /// La ruta que se dibuja en el mapa: el camino del vehículo en un viaje
  /// simulado libre, la propuesta elegida o el recorrido del destino de la
  /// simulación (el mismo camino que hará el vehículo simulado).
  RutaPropuesta? get rutaEnMapa =>
      recorridoSimulado ?? propuesta ?? destinoSimulado?.comoRuta;

  /// Distancia del recorrido elegido, en km. Prioridad: ruta propuesta,
  /// destino de la simulación y, si no hay API, los valores fijos del demo.
  double get distance =>
      recorridoSimulado?.distanciaKm ??
      propuesta?.distanciaKm ??
      (destinos != null && route < destinos!.length
          ? destinos![route].distanciaKm
          : (route == 0 ? 4.8 : 6.2));

  // Traducción entre los colores que envía la API y el índice de fase local.
  static const _colores = {'verde': 0, 'amarillo': 1, 'rojo': 2};
  static const _nombresColor = ['Verde', 'Amarillo', 'Rojo'];

  /// Fase que muestra el semáforo (0 verde, 1 amarillo, 2 rojo): la de la
  /// simulación en vivo o la del ciclo demo. Es -1 cuando en vivo no hay dato
  /// (aún no hay semáforo en la ruta, o está apagado): todas las luces apagadas.
  /// En vivo nunca se cae al ciclo demo, para no mostrar un color inventado.
  int get fase => enVivo ? (_colores[semaforoVivo?.color] ?? -1) : phase;

  /// Segundos para el cambio tal como se muestran: «—» si en vivo no hay dato,
  /// y «≈» delante cuando la simulación solo puede estimarlos (`exacto` false,
  /// con un controlador adaptativo).
  String get textoSegundos {
    if (!enVivo) return '${seconds}s';
    final s = semaforoVivo;
    if (s == null || s.segundos == null || fase < 0) return '—';
    return '${s.exacto ? '' : '≈'}${s.segundos}s';
  }

  /// Color del panel del semáforo según la fase: verde, amarillo, rojo o gris
  /// cuando no hay dato.
  Color get signalColor => fase < 0
      ? subdued
      : [const Color(0xFF6BD5A0), yellow, const Color(0xFFFF7773)][fase];

  /// Título del panel del semáforo: el cruce en vivo, o un mensaje según el
  /// estado del recorrido (entrando a la vía, llegada, reinicio).
  String get nombreSemaforo {
    if (viaje == null) return 'Av. Alameda';
    if (viaje!.esGps && !viaje!.tieneUbicacion) return 'Buscando tu ubicación…';
    if (viaje!.estado == 'esperando') return 'Entrando a la vía…';
    if (viaje!.estado == 'llego') return 'Llegaste a ${viaje!.destino}';
    if (viaje!.estado == 'reiniciado') return 'Simulación reiniciada';
    final s = semaforoVivo;
    return s == null ? 'Sin semáforos en la ruta' : s.nombre;
  }

  /// Línea secundaria del panel: el cambio de color que viene y, en vivo, la
  /// distancia hasta el cruce.
  String get cambioSemaforo {
    final s = semaforoVivo;
    if (s == null) {
      if (!enVivo) {
        return ['Verde → amarillo', 'Amarillo → rojo', 'Rojo → verde'][phase];
      }
      return viaje!.esGps ? 'Siguiendo tu ubicación' : 'Simulación en vivo';
    }
    if (fase < 0) {
      final motivo = s.color == 'apagado'
          ? 'Semáforo apagado'
          : 'Sin datos del semáforo';
      return '$motivo · a ${s.distanciaM} m';
    }
    final siguiente = _colores[s.siguiente];
    final cambio = siguiente == null
        ? _nombresColor[fase]
        : '${_nombresColor[fase]} → ${_nombresColor[siguiente].toLowerCase()}';
    return '$cambio · a ${s.distanciaM} m';
  }

  @override
  void initState() {
    super.initState();
    // Un solo reloj de 1 s: en vivo consulta el viaje; en demo avanza el ciclo
    // del semáforo (verde 30 s, amarillo 5 s, rojo 25 s).
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (reiniciandoSim) unawaited(cargarAjustes());
      if (enVivo) {
        actualizarViaje();
        return;
      }
      setState(() {
        if (seconds > 1) {
          seconds--;
        } else {
          phase = (phase + 1) % 3;
          seconds = [30, 5, 25][phase];
        }
      });
    });
    cargarDestinos();
    WidgetsBinding.instance.addPostFrameCallback((_) => prepararUbicacion());
  }

  /// Al abrir: si el usuario nunca eligió cómo compartir su ubicación, se le
  /// pregunta; si ya eligió, se activa sin volver a preguntar.
  Future<void> prepararUbicacion() async {
    final guardada = await gps.preferenciaGuardada();
    if (!mounted) return;
    if (guardada == null) {
      await cambiarUbicacion();
      return;
    }
    setState(() => preferencia = guardada);
    if (guardada.activa) await activarUbicacion(avisar: false);
  }

  /// Muestra la hoja de ubicación, guarda lo elegido y vuelve a pedir el
  /// permiso con la nueva precisión. Devuelve si quedó activa.
  Future<bool> cambiarUbicacion({bool avisar = true}) async {
    final eleccion = await elegirUbicacion(context, actual: preferencia);
    if (eleccion == null || !mounted) return ubicacionActiva;
    await gps.guardarPreferencia(eleccion);
    if (!mounted) return false;
    _detenerUbicacion();
    setState(() {
      preferencia = eleccion;
      permiso = null;
      miUbicacion = null;
    });
    if (!eleccion.activa) {
      // Sin ubicación, un viaje GPS en curso ya no puede seguirse.
      if (navigating && viaje?.esGps == true) await alternarRecorrido();
      return false;
    }
    return activarUbicacion(avisar: avisar);
  }

  bool get ubicacionActiva => _ubicaciones != null;

  /// Pide el permiso según la preferencia y empieza a seguir la ubicación.
  /// Con [avisar], explica al usuario por qué no se pudo.
  Future<bool> activarUbicacion({bool avisar = true}) async {
    final pref = preferencia;
    if (pref == null || !pref.activa) return false;
    if (_ubicaciones != null) return true;
    final r = await gps.permitir(pref);
    if (!mounted) return false;
    setState(() => permiso = r);
    if (!r.concedido) {
      if (avisar) avisarPermiso(r);
      return false;
    }
    final soloAproximado = r == ResultadoPermiso.soloAproximado;
    if (soloAproximado && avisar) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'El sistema solo permite ubicación aproximada: el próximo '
            'semáforo será una estimación',
          ),
        ),
      );
    }
    _ubicaciones = gps
        .seguir(pref, sistemaAproximado: soloAproximado)
        .listen(
          alMoverse,
          onError: (_) {
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Se perdió la señal del GPS')),
            );
          },
        );
    return true;
  }

  void _detenerUbicacion() {
    final s = _ubicaciones;
    _ubicaciones = null;
    _ubicacionPendiente = null;
    unawaited(s?.cancel());
  }

  /// Explica por qué no hay ubicación y, si hace falta, lleva a los ajustes.
  void avisarPermiso(ResultadoPermiso r, {String? texto}) {
    final mensaje =
        texto ??
        switch (r) {
          ResultadoPermiso.servicioApagado =>
            'La ubicación del celular está apagada',
          ResultadoPermiso.denegadoSiempre =>
            'Vía no tiene permiso de ubicación',
          _ => 'Sin permiso de ubicación: el mapa no te mostrará',
        };
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensaje),
        action: r == ResultadoPermiso.denegadoSiempre
            ? SnackBarAction(label: 'Ajustes', onPressed: gps.abrirAjustes)
            : null,
      ),
    );
  }

  /// Nueva ubicación del usuario: se dibuja, se envía si hay un viaje GPS y,
  /// si la cámara lo está siguiendo, la mueve.
  void alMoverse(Posicion p) {
    if (!mounted) return;
    setState(() => miUbicacion = p);
    if (viaje?.esGps == true) unawaited(enviarUbicacion(p));
    if (siguiendo && (navigating || rutaEnMapa == null)) seguirConCamara();
  }

  /// Lo que sigue la cámara: el vehículo en un viaje simulado; si no, el
  /// usuario.
  LatLng? get objetivoCamara =>
      enVivo && !viaje!.esGps ? viaje!.posicion : miUbicacion?.punto;

  void seguirConCamara() {
    final objetivo = objetivoCamara;
    if (objetivo == null) return;
    mapa.seguir(
      objetivo,
      rumbo: enVivo && !viaje!.esGps ? null : miUbicacion?.rumbo,
      conduccion: true,
    );
  }

  /// El usuario tocó el mapa: la cámara deja de seguirlo.
  void dejarDeSeguir() {
    if (siguiendo) setState(() => siguiendo = false);
  }

  /// Botón de recentrar (y cambios de ruta o de vista): durante un recorrido,
  /// o sin ruta elegida, la cámara sigue al usuario (si aún no se sabe dónde
  /// está, muestra la ruta y lo sigue en cuanto llega su ubicación); con una
  /// ruta elegida y sin recorrido, la encuadra completa.
  void recentrar() {
    if (alternativasMapa.isNotEmpty && !navigating) {
      setState(() => siguiendo = false);
      mapa.encuadrar([for (final r in alternativasVisibles) ...r.trazado]);
      return;
    }
    final objetivo = objetivoCamara;
    final ruta = rutaEnMapa;
    final seguir = navigating || ruta == null;
    setState(() => siguiendo = seguir);
    if (seguir && objetivo != null) {
      seguirConCamara();
    } else if (ruta != null) {
      mapa.encuadrar(ruta.trazado, inclinacion: MapaLowPoly.inclinacion);
    } else {
      mapa.mover(plazaDeArmas.punto, 15, inclinacion: MapaLowPoly.inclinacion);
    }
  }

  /// Pide los destinos a la simulación. Si responde, el selector muestra sus
  /// destinos y los recorridos pueden ir en vivo; si falla, la app sigue en demo.
  Future<void> cargarDestinos() async {
    try {
      final lista = await api.destinos();
      if (mounted && lista.isNotEmpty) {
        setState(() => destinos = lista);
        recentrar(); // muestra el recorrido de demostración elegido
        unawaited(cargarAjustes());
      }
    } catch (_) {
      // Sin API: la app sigue en modo demo.
    }
  }

  /// Lee la velocidad y el horario de la simulación. Si el perfil no
  /// corresponde al horario elegido (p. ej. otro usuario lo cambió), el panel
  /// muestra el que corresponde; punta mañana y punta tarde comparten perfil.
  Future<void> cargarAjustes() async {
    try {
      final a = await api.ajustes();
      if (!mounted) return;
      setState(() {
        ajustesSim = a;
        reiniciandoSim = !a.lista;
        if (horarioActual.perfil != a.perfil) {
          horarioElegido = horariosSimulacion
              .firstWhere(
                (h) => h.perfil == a.perfil,
                orElse: () => horarioActual,
              )
              .id;
        }
      });
      ajustesCambiaron.value++;
    } catch (_) {
      // Sin ajustes: el panel no se muestra o conserva lo último conocido.
    }
  }

  /// Cambia la velocidad o el horario. Solo sin recorrido en curso. Elegir
  /// punta mañana con la simulación en punta tarde (o al revés) no reinicia
  /// nada: usan los mismos datos.
  Future<void> cambiarAjustesSim({
    double? velocidad,
    HorarioSimulacion? horario,
  }) async {
    if (navigating) return;
    final actual = ajustesSim;
    final perfil = horario != null && horario.perfil != actual?.perfil
        ? horario.perfil
        : null;
    if (horario != null) {
      setState(() => horarioElegido = horario.id);
      ajustesCambiaron.value++;
    }
    if (velocidad == null && perfil == null) return;
    try {
      final a = await api.cambiarAjustes(velocidad: velocidad, perfil: perfil);
      if (!mounted) return;
      setState(() {
        ajustesSim = a;
        reiniciandoSim = !a.lista;
      });
      ajustesCambiaron.value++;
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is ViaApiException
                ? 'No se pudo cambiar: ${e.mensaje}'
                : 'Sin conexión con la simulación',
          ),
        ),
      );
      unawaited(cargarAjustes());
    }
  }

  /// Consulta el estado del viaje en vivo; la llama el reloj cada segundo.
  /// [consultando] evita pedidos superpuestos si la API tarda más de 1 s, y se
  /// descarta la respuesta si entretanto el viaje terminó o cambió.
  Future<void> actualizarViaje() async {
    final actual = viaje;
    if (actual == null || consultando || !actual.activo) return;
    consultando = true;
    try {
      final nuevo = await api.viaje(actual.id);
      if (mounted && viaje?.id == actual.id) {
        setState(() => viaje = nuevo);
        if (siguiendo && !nuevo.esGps) seguirConCamara();
      }
    } catch (_) {
      // Se reintenta en el siguiente segundo.
    } finally {
      consultando = false;
    }
  }

  /// Acción del botón Iniciar / Finalizar recorrido.
  ///
  /// Al finalizar, deja de seguir el GPS y termina el viaje sin esperar
  /// respuesta. Al iniciar: una ruta propuesta va como viaje GPS (o simulado,
  /// con «Simular recorrido»); un destino de la simulación, como viaje
  /// simulado; sin backend, en demo.
  Future<void> alternarRecorrido() async {
    if (navigating) {
      final actual = viaje;
      _ubicacionPendiente = null;
      setState(() {
        navigating = false;
        viaje = null;
        recorridoSimulado = null;
      });
      if (actual != null) {
        unawaited(api.finalizarViaje(actual.id).catchError((_) {}));
      }
      recentrar();
      return;
    }
    if (reiniciandoSim && proximoSimulado) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'La simulación está cambiando de horario: espera unos segundos',
          ),
        ),
      );
      return;
    }
    setState(() => navigating = true);
    recentrar();
    final ruta = propuesta;
    if (ruta != null) {
      return simularPropuesta
          ? iniciarViajeSimuladoLibre(ruta)
          : iniciarViajeGps(ruta);
    }
    if (destinos == null) return; // modo demo
    // Crear el viaje puede tardar varios segundos. Si mientras tanto se finaliza
    // el recorrido, o se inicia otro, este viaje ya no corresponde: se retira de
    // la simulación en vez de dejar el vehículo abierto.
    final intento = ++_intentoViaje;
    bool vigente() => mounted && navigating && intento == _intentoViaje;
    try {
      final nuevo = await api.crearViaje(route);
      if (vigente()) {
        setState(() => viaje = nuevo);
      } else {
        unawaited(api.finalizarViaje(nuevo.id).catchError((_) {}));
      }
    } catch (_) {
      if (!mounted || !vigente()) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sin conexión con la simulación: modo demo'),
        ),
      );
    }
  }

  /// Viaje simulado por la ruta propuesta: un vehículo de la simulación va de
  /// A a B por la ruta más rápida (las paradas intermedias no se usan). Si un
  /// punto queda fuera del área simulada, el recorrido no empieza y se explica
  /// por qué; sin backend, sigue en demo.
  Future<void> iniciarViajeSimuladoLibre(RutaPropuesta ruta) async {
    final intento = ++_intentoViaje;
    bool vigente() => mounted && navigating && intento == _intentoViaje;
    void aviso(String texto) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(texto)));
    }

    if (ruta.paradas.length > 2) {
      aviso('La simulación va directo de A a B, sin las paradas intermedias');
    }
    try {
      final (nuevo, recorrido) = await api.crearViajeSimuladoLibre(
        origen: ruta.paradas.first,
        destino: ruta.paradas.last,
      );
      if (!vigente()) {
        unawaited(api.finalizarViaje(nuevo.id).catchError((_) {}));
        return;
      }
      setState(() {
        viaje = nuevo;
        recorridoSimulado = recorrido;
      });
      recentrar();
    } on ViaApiException catch (e) {
      if (!vigente()) return;
      if (e.status == 400) {
        // El backend explica por qué no se puede (p. ej. fuera del área).
        setState(() => navigating = false);
        recentrar();
        aviso('No se puede simular: ${e.mensaje}');
      } else {
        aviso('Sin conexión con la simulación: modo demo');
      }
    } catch (_) {
      if (vigente()) aviso('Sin conexión con la simulación: modo demo');
    }
  }

  /// Viaje GPS por la ruta propuesta: pide permiso de ubicación, crea el viaje
  /// en el backend y le envía cada ubicación. Sin permiso o sin backend, el
  /// recorrido sigue en demo.
  Future<void> iniciarViajeGps(RutaPropuesta ruta) async {
    final intento = ++_intentoViaje;
    bool vigente() => mounted && navigating && intento == _intentoViaje;
    void aviso(String texto) {
      if (!vigente()) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(texto)));
    }

    // Si el usuario no ha elegido cómo compartir su ubicación, se le pregunta.
    if (preferencia == null || !preferencia!.activa) {
      await cambiarUbicacion(avisar: false);
      if (!vigente()) return;
    }
    if (!await activarUbicacion(avisar: false)) {
      if (!vigente()) return;
      avisarPermiso(
        permiso ?? ResultadoPermiso.denegado,
        texto: 'Activa la ubicación para seguir la ruta en vivo: modo demo',
      );
      return;
    }
    if (!vigente()) return;
    try {
      final nuevo = await api.crearViajeGps(
        trazado: ruta.trazadoLatLon,
        destino: ruta.paradas.last.nombre,
      );
      if (!vigente()) {
        unawaited(api.finalizarViaje(nuevo.id).catchError((_) {}));
        return;
      }
      setState(() => viaje = nuevo);
      // La última ubicación conocida va de inmediato, sin esperar a moverse.
      final ultima = miUbicacion;
      if (ultima != null) unawaited(enviarUbicacion(ultima));
      recentrar();
    } catch (_) {
      aviso('Sin conexión con el backend: modo demo');
    }
  }

  /// Envía una ubicación al backend. Si hay otra en camino, guarda solo la
  /// última y la envía al terminar, para no acumular pedidos atrasados.
  Future<void> enviarUbicacion(Posicion p) async {
    final actual = viaje;
    if (actual == null || !actual.activo) return;
    if (_enviandoUbicacion) {
      _ubicacionPendiente = p;
      return;
    }
    _enviandoUbicacion = true;
    try {
      final nuevo = await api.enviarUbicacion(actual.id, p);
      if (mounted && viaje?.id == actual.id) setState(() => viaje = nuevo);
    } catch (_) {
      // Se reintenta con la próxima ubicación.
    } finally {
      _enviandoUbicacion = false;
      final siguiente = _ubicacionPendiente;
      _ubicacionPendiente = null;
      if (siguiente != null) unawaited(enviarUbicacion(siguiente));
    }
  }

  /// Abre la pantalla «Proponer ruta». Si hay un recorrido en curso lo termina
  /// primero. La ruta que devuelve se agrega al selector y queda elegida.
  Future<void> proponerRuta() async {
    if (navigating) await alternarRecorrido();
    if (!mounted) return;
    final nueva = await Navigator.push<RutaPropuesta>(
      context,
      MaterialPageRoute(
        builder: (_) => ProponerRutaPage(
          buscador: widget.buscador,
          enrutador: widget.enrutador,
          constructorMapa: widget.constructorMapa,
          origen: miUbicacion == null
              ? null
              : Lugar(
                  'Mi ubicación',
                  miUbicacion!.punto,
                  detalle: preferencia?.exacta == true
                      ? ''
                      : 'aproximada, ${preferencia?.etiqueta ?? ''}',
                ),
          posicion: marcadorUsuario,
        ),
      ),
    );
    if (nueva == null || !mounted) return;
    setState(() {
      propuestas.add(nueva);
      route = primeraPropuesta + propuestas.length - 1;
    });
    recentrar(); // muestra la ruta nueva completa
  }

  /// El usuario tocó el mapa: ese punto es el destino. Se calculan las rutas
  /// desde su ubicación (o desde Plaza de Armas si no se conoce) y se muestran
  /// para que elija una.
  Future<void> tocarMapa(LatLng punto) async {
    if (navigating) return;
    if (buscando) cerrarBusqueda();
    final version = ++_versionAlternativas;
    setState(() {
      capasAbiertas = false;
      destinoMapa = Lugar('Destino elegido', punto);
      alternativasMapa = const [];
      avisoAlternativas = null;
      calculandoAlternativas = true;
    });
    final destino = await buscadorMapa.nombrar(punto);
    if (!mounted || version != _versionAlternativas) return;
    setState(() => destinoMapa = destino);
    await calcularAlternativas();
  }

  /// Destino elegido en la búsqueda: se calculan las rutas igual que al tocar
  /// el mapa.
  Future<void> elegirDestino(Lugar lugar) async {
    if (navigating) return;
    cerrarBusqueda();
    setState(() {
      capasAbiertas = false;
      destinoMapa = lugar;
    });
    await calcularAlternativas();
  }

  /// La lupa se expande en la barra de búsqueda. No durante un recorrido.
  void abrirBusqueda() {
    if (navigating) return;
    setState(() {
      buscando = true;
      capasAbiertas = false;
    });
  }

  void cerrarBusqueda() {
    _esperaBusqueda?.cancel();
    _versionBusqueda++;
    textoBusqueda.clear();
    setState(() {
      buscando = false;
      resultadosBusqueda = const [];
      buscandoLugares = false;
      avisoBusqueda = null;
    });
  }

  /// Busca lugares mientras se escribe, tras una pausa de 400 ms.
  void alEscribirBusqueda(String texto) {
    _esperaBusqueda?.cancel();
    final consulta = texto.trim();
    if (consulta.length < 3) {
      _versionBusqueda++;
      setState(() {
        resultadosBusqueda = const [];
        buscandoLugares = false;
        avisoBusqueda = null;
      });
      return;
    }
    _esperaBusqueda = Timer(
      const Duration(milliseconds: 400),
      () => buscarLugares(consulta),
    );
  }

  /// Pide al backend hasta 5 lugares que coinciden con [consulta].
  Future<void> buscarLugares(String consulta) async {
    final version = ++_versionBusqueda;
    setState(() {
      buscandoLugares = true;
      avisoBusqueda = null;
    });
    bool vigente() => mounted && buscando && version == _versionBusqueda;
    try {
      final lugares = await buscadorMapa.buscar(consulta);
      if (!vigente()) return;
      setState(() {
        resultadosBusqueda = lugares;
        avisoBusqueda = lugares.isEmpty
            ? 'Sin resultados para «$consulta»'
            : null;
      });
    } on ServicioMapaException catch (e) {
      if (vigente()) setState(() => avisoBusqueda = e.mensaje);
    } catch (_) {
      if (vigente()) {
        setState(() => avisoBusqueda = 'Sin conexión con el buscador');
      }
    } finally {
      if (vigente()) setState(() => buscandoLugares = false);
    }
  }

  /// Abre el panel «Capas del mapa» (cierra la búsqueda si estaba abierta).
  void abrirCapas() {
    if (buscando) cerrarBusqueda();
    setState(() => capasAbiertas = true);
  }

  void cerrarCapas() => setState(() => capasAbiertas = false);

  /// Activa o apaga los recorridos de demostración (desde «Configuración»).
  /// No se cambia con un recorrido en curso. Al apagarlos, si había un
  /// recorrido de demostración elegido, queda la última ruta del usuario (o
  /// ninguna, y la pantalla vuelve a quedar limpia).
  void cambiarRecorridosDemo(bool activos) {
    if (navigating || activos == recorridosDemo) return;
    setState(() {
      recorridosDemo = activos;
      if (!activos && route < primeraPropuesta) {
        route = propuestas.isEmpty
            ? 0
            : primeraPropuesta + propuestas.length - 1;
      }
    });
    recentrar();
  }

  /// Abre la vista «Configuración».
  Future<void> abrirConfiguracion() async {
    if (buscando) cerrarBusqueda();
    setState(() => capasAbiertas = false);
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => ConfiguracionPage(
          recorridosDemo: recorridosDemo,
          bloqueado: navigating,
          conSimulacion: destinos != null,
          alCambiarRecorridosDemo: cambiarRecorridosDemo,
        ),
      ),
    );
  }

  /// Cambia la hora del viaje y, si hay un destino elegido, recalcula.
  void cambiarHoraViaje(HoraViaje nueva) {
    setState(() => horaViaje = nueva);
    if (destinoMapa != null) calcularAlternativas();
  }

  /// Pide las rutas hasta [destinoMapa] para la hora del viaje y las muestra.
  Future<void> calcularAlternativas() async {
    final destino = destinoMapa;
    if (destino == null) return;
    final version = ++_versionAlternativas;
    final origen = miUbicacion == null
        ? plazaDeArmas
        : Lugar('Mi ubicación', miUbicacion!.punto);
    setState(() {
      siguiendo = false;
      alternativasMapa = const [];
      alternativaElegida = 0;
      avisoAlternativas = null;
      calculandoAlternativas = true;
    });
    bool vigente() => mounted && version == _versionAlternativas;
    try {
      final rutas = await enrutadorMapa.calcular(
        [origen, destino],
        salida: horaViaje.salida,
        llegada: horaViaje.llegada,
      );
      if (!vigente()) return;
      setState(() {
        alternativasMapa = rutas;
        avisoAlternativas = rutas.isEmpty
            ? 'No hay rutas en auto hasta ese punto'
            : null;
      });
      if (rutas.isNotEmpty) {
        mapa.encuadrar([for (final r in rutas) ...r.trazado]);
      }
    } on ServicioMapaException catch (e) {
      if (vigente()) setState(() => avisoAlternativas = e.mensaje);
    } catch (_) {
      if (vigente()) {
        setState(
          () => avisoAlternativas = 'Sin conexión con el servicio de rutas',
        );
      }
    } finally {
      if (vigente()) setState(() => calculandoAlternativas = false);
    }
  }

  /// Descarta el destino tocado y vuelve al recorrido que estaba elegido.
  void cerrarAlternativas() {
    setState(() {
      _versionAlternativas++;
      horaViaje = const HoraViaje.ahora();
      destinoMapa = null;
      alternativasMapa = const [];
      calculandoAlternativas = false;
      avisoAlternativas = null;
    });
    recentrar();
  }

  /// La alternativa elegida pasa al selector como ruta propuesta (★), lista
  /// para «Iniciar recorrido» o «Simular recorrido».
  void usarAlternativa() {
    final elegida = alternativasVisibles[elegidaVisible];
    setState(() {
      propuestas.add(elegida);
      route = primeraPropuesta + propuestas.length - 1;
      _versionAlternativas++;
      horaViaje = const HoraViaje.ahora();
      destinoMapa = null;
      alternativasMapa = const [];
    });
    recentrar();
  }

  @override
  void dispose() {
    // Al salir, detiene el reloj y retira el vehículo si quedaba un viaje activo.
    timer.cancel();
    _esperaBusqueda?.cancel();
    textoBusqueda.dispose();
    ajustesCambiaron.dispose();
    _detenerUbicacion();
    final actual = viaje;
    if (actual != null && actual.activo) {
      unawaited(api.finalizarViaje(actual.id).catchError((_) {}));
    }
    super.dispose();
  }

  /// Encuadra la vista como un teléfono: hasta 430 px de ancho y un alto mínimo
  /// de 640 px. En pantallas anchas (Chrome de escritorio) se centra con bordes
  /// redondeados.
  @override
  Widget build(BuildContext context) => Scaffold(
    // El teclado (p. ej. al buscar con la lupa) va encima de la app: no le
    // quita espacio a la vista ni la achica.
    resizeToAvoidBottomInset: false,
    body: SafeArea(
      // Con el teclado abierto el sistema deja el margen inferior en 0; se
      // mantiene el de siempre para que la vista no cambie de tamaño.
      maintainBottomViewPadding: true,
      child: LayoutBuilder(
        builder: (context, viewport) {
          final framed = viewport.maxWidth > 500;
          final availableHeight = math.max(
            1.0,
            viewport.maxHeight - (framed ? 32 : 0),
          );
          final height = math.min(availableHeight, 900.0);
          final width = math.min(viewport.maxWidth, 430.0);
          // En ventanas bajas, FittedBox escala toda la vista para que no haya scroll.
          return Center(
            child: FittedBox(
              fit: BoxFit.contain,
              child: SizedBox(
                width: width,
                height: math.max(height, 640.0),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(framed ? 28 : 0),
                  child: drivingView(width, math.max(height, 640.0)),
                ),
              ),
            ),
          );
        },
      ),
    ),
  );

  /// Vista completa, en capas de abajo hacia arriba: escena de la ciudad
  /// en vista de conducción, degradado para que se lea el texto, encabezado,
  /// semáforo, indicación de la ruta y controles de recorrido.
  Widget drivingView(double width, double height) {
    return Stack(
      key: const Key('driving-view'),
      fit: StackFit.expand,
      children: [
        Semantics(
          label: 'Mapa de la ciudad en 3D, siguiendo tu ruta.',
          child: mapaPrincipal(),
        ),
        const IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xE611151D),
                  Color(0x0011151D),
                  Color(0x0011151D),
                  Color(0xF011151D),
                ],
                stops: [0, .28, .70, 1],
              ),
            ),
          ),
        ),
        Positioned(
          top: 14,
          left: 14,
          right: 18,
          // La lupa se expande en la barra de búsqueda, que tapa el encabezado
          // mientras está abierta.
          child: buscando ? barraBusqueda() : encabezado(),
        ),
        if (capaSemaforos && muestraGuia)
          Positioned(top: 72, left: 16, right: 16, child: trafficLight()),
        if (muestraGuia)
          Positioned(
            top: capaSemaforos ? 167 : 74,
            left: 16,
            right: 16,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xC9181D25),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  enVivo
                      ? '↑  Hacia ${viaje!.destino}'
                      : propuesta != null
                      ? propuesta!.pasos.first.indicacion
                      : route == 0
                      ? '↑  Continúa por Av. Alameda'
                      : '↗  Hacia Parque Forestal',
                  style: const TextStyle(color: yellow, fontSize: 11),
                ),
              ),
            ),
          ),
        // Abajo: el botón de capas (izquierda) y el de recentrar (derecha) van
        // siempre justo encima del panel, que crece con «Simular recorrido» y
        // «Ajustes de simulación»: así nunca tapan sus opciones. El panel es el
        // de capas si está abierto, el de alternativas si se eligió un destino
        // o, si no, los controles de recorrido.
        Positioned(
          bottom: 16,
          left: 14,
          right: 14,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (!capasAbiertas) botonCapas(),
                  const Spacer(),
                  botonRecentrar(),
                ],
              ),
              // Sin recorridos de demostración ni rutas del usuario, la vista
              // queda limpia: solo los botones sobre el mapa.
              if (capasAbiertas ||
                  eligiendoAlternativa ||
                  hayPanelRecorrido) ...[
                const SizedBox(height: 10),
                capasAbiertas
                    ? panelCapas()
                    : eligiendoAlternativa
                    ? panelAlternativas()
                    : routeControls(),
              ],
            ],
          ),
        ),
        if (buscando)
          Positioned(
            top: 70,
            left: 14,
            right: 18,
            child: resultadosDeBusqueda(),
          ),
      ],
    );
  }

  /// Encabezado sin búsqueda abierta: lupa, marca, ubicación y modo.
  Widget encabezado() => Row(
    children: [
      botonBuscar(),
      const SizedBox(width: 8),
      const Text(
        'vía',
        style: TextStyle(
          fontSize: 25,
          fontWeight: FontWeight.w800,
          letterSpacing: -1,
        ),
      ),
      Expanded(
        child: Align(
          alignment: Alignment.centerRight,
          child: indicadorUbicacion(),
        ),
      ),
      const SizedBox(width: 9),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: yellow.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          enVivo ? 'EN VIVO' : 'DEMO',
          key: const Key('mode-chip'),
          style: const TextStyle(fontSize: 8, color: yellow, letterSpacing: 1),
        ),
      ),
      IconButton(
        key: const Key('settings-button'),
        tooltip: 'Configuración',
        onPressed: abrirConfiguracion,
        visualDensity: VisualDensity.compact,
        icon: const Icon(Icons.settings_outlined, color: subdued, size: 20),
      ),
    ],
  );

  /// Botón redondo de la lupa: se expande en la barra de búsqueda. Durante un
  /// recorrido no se puede buscar otro destino.
  Widget botonBuscar() => Material(
    color: surface,
    shape: const CircleBorder(side: BorderSide(color: Color(0xFF454A53))),
    child: IconButton(
      key: const Key('search-button'),
      tooltip: 'Buscar destino',
      onPressed: navigating ? null : abrirBusqueda,
      icon: Icon(
        Icons.search_rounded,
        color: navigating ? subdued : yellow,
        size: 22,
      ),
    ),
  );

  /// Barra de búsqueda: volver, campo «¿A dónde vas?» y un indicador mientras
  /// se busca.
  Widget barraBusqueda() => Container(
    key: const Key('search-bar'),
    height: 48,
    padding: const EdgeInsets.symmetric(horizontal: 4),
    decoration: cardDecoration().copyWith(
      borderRadius: BorderRadius.circular(24),
    ),
    child: Row(
      children: [
        IconButton(
          key: const Key('close-search'),
          tooltip: 'Cerrar búsqueda',
          onPressed: cerrarBusqueda,
          icon: const Icon(Icons.arrow_back_rounded, color: subdued, size: 20),
        ),
        Expanded(
          child: TextField(
            key: const Key('map-search-field'),
            controller: textoBusqueda,
            autofocus: true,
            textInputAction: TextInputAction.search,
            onChanged: alEscribirBusqueda,
            onSubmitted: (t) {
              if (t.trim().isEmpty) return;
              _esperaBusqueda?.cancel();
              buscarLugares(t.trim());
            },
            style: const TextStyle(fontSize: 14),
            decoration: const InputDecoration(
              hintText: '¿A dónde vas?',
              hintStyle: TextStyle(color: subdued, fontSize: 14),
              border: InputBorder.none,
              isDense: true,
            ),
          ),
        ),
        if (buscandoLugares)
          const Padding(
            padding: EdgeInsets.all(12),
            child: SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: yellow),
            ),
          ),
      ],
    ),
  );

  /// Resultados bajo la barra de búsqueda. Tocar uno lo deja como destino y
  /// calcula las rutas, igual que tocar el mapa.
  Widget resultadosDeBusqueda() => Container(
    key: const Key('search-results'),
    padding: const EdgeInsets.symmetric(vertical: 6),
    decoration: cardDecoration(),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (avisoBusqueda != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Text(
              avisoBusqueda!,
              key: const Key('search-error'),
              style: const TextStyle(fontSize: 11, color: Color(0xFFFF7773)),
            ),
          ),
        for (var i = 0; i < resultadosBusqueda.length; i++)
          InkWell(
            key: Key('search-result-$i'),
            onTap: () => elegirDestino(resultadosBusqueda[i]),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              child: Row(
                children: [
                  const Icon(Icons.place_outlined, color: subdued, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          resultadosBusqueda[i].nombre,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (resultadosBusqueda[i].detalle.isNotEmpty)
                          Text(
                            resultadosBusqueda[i].detalle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10,
                              color: subdued,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (resultadosBusqueda.isEmpty && avisoBusqueda == null)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Text(
              'También puedes tocar el mapa para elegir el destino',
              key: Key('search-hint'),
              style: TextStyle(fontSize: 11, color: subdued),
            ),
          ),
        // Rutas con paradas intermedias: la pantalla «Proponer ruta».
        InkWell(
          key: const Key('search-propose-route'),
          onTap: () {
            cerrarBusqueda();
            proponerRuta();
          },
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Icon(Icons.add_road_rounded, color: yellow, size: 18),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Proponer ruta con paradas',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: yellow),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  /// Botón redondo de capas, con cuántas están encendidas: despliega el panel
  /// «Capas del mapa».
  Widget botonCapas() => Badge(
    label: Text('$capasActivas'),
    isLabelVisible: capasActivas > 0,
    backgroundColor: yellow,
    textColor: const Color(0xFF161A21),
    child: Material(
      color: surface,
      shape: const CircleBorder(side: BorderSide(color: Color(0xFF454A53))),
      child: IconButton(
        key: const Key('layers-button'),
        tooltip: 'Capas del mapa',
        onPressed: abrirCapas,
        icon: const Icon(Icons.layers_outlined, color: yellow, size: 20),
      ),
    ),
  );

  /// Panel «Capas del mapa»: recorridos alternativos, congestión de tráfico y
  /// tiempos de semáforo. Los cambios se ven al instante en el mapa.
  Widget panelCapas() => Container(
    key: const Key('layers-panel'),
    padding: const EdgeInsets.fromLTRB(12, 4, 8, 12),
    decoration: cardDecoration(),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.layers_outlined, color: yellow, size: 19),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Capas del mapa',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              key: const Key('close-layers'),
              tooltip: 'Cerrar capas',
              onPressed: cerrarCapas,
              visualDensity: VisualDensity.compact,
              icon: const Icon(
                Icons.keyboard_arrow_down_rounded,
                color: subdued,
                size: 22,
              ),
            ),
          ],
        ),
        filaCapa(
          clave: 'layer-alternatives',
          icono: Icons.alt_route_rounded,
          titulo: 'Recorridos alternativos',
          detalle: 'Hasta 3 rutas que evitan el tráfico al elegir un destino',
          valor: capaAlternativas,
          alCambiar: (v) => setState(() {
            capaAlternativas = v;
            alternativaElegida = 0;
          }),
        ),
        filaCapa(
          clave: 'layer-traffic',
          icono: Icons.speed_rounded,
          titulo: 'Congestión de tráfico',
          detalle: 'Colorea la ruta según la velocidad simulada',
          valor: capaCongestion,
          alCambiar: (v) => setState(() => capaCongestion = v),
        ),
        if (capaCongestion)
          Padding(
            padding: const EdgeInsets.only(left: 38, bottom: 4),
            child: leyendaTrafico(),
          ),
        filaCapa(
          clave: 'layer-lights',
          icono: Icons.traffic_outlined,
          titulo: 'Tiempos de semáforo',
          detalle: 'Próximo semáforo y segundos para el cambio',
          valor: capaSemaforos,
          alCambiar: (v) => setState(() => capaSemaforos = v),
        ),
        const SizedBox(height: 4),
        const Text(
          'Datos de la simulación de Las Condes y Providencia',
          style: TextStyle(fontSize: 9, color: subdued),
        ),
        const SizedBox(height: 9),
        Padding(
          padding: const EdgeInsets.only(right: 4),
          child: SizedBox(
            height: 40,
            child: FilledButton(
              key: const Key('layers-done'),
              onPressed: cerrarCapas,
              style: FilledButton.styleFrom(
                backgroundColor: yellow,
                foregroundColor: const Color(0xFF161A21),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Text(
                'Listo',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  /// Una capa del panel: ícono, nombre, qué hace e interruptor.
  Widget filaCapa({
    required String clave,
    required IconData icono,
    required String titulo,
    required String detalle,
    required bool valor,
    required ValueChanged<bool> alCambiar,
  }) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: yellow.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icono, color: yellow, size: 17),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  detalle,
                  style: const TextStyle(fontSize: 10, color: subdued),
                ),
              ],
            ),
          ),
          Switch(key: Key(clave), value: valor, onChanged: alCambiar),
        ],
      ),
    ),
  );

  /// Marcador del usuario en el mapa, con la zona si la ubicación es
  /// aproximada o imprecisa.
  MarcadorPosicion? get marcadorUsuario => miUbicacion == null
      ? null
      : MarcadorPosicion(
          miUbicacion!.punto,
          radioM: miUbicacion!.precisionM ?? 0,
        );

  static const _hexFase = ['#6BD5A0', '#F5CB45', '#FF7773'];

  /// Mapa navegable de fondo: la ruta elegida (propuesta o de la simulación)
  /// con sus paradas y semáforos (el próximo con su color actual) y el usuario
  /// o el vehículo simulado.
  Widget mapaPrincipal() {
    // Eligiendo destino en el mapa se dibujan todas las alternativas y la
    // elegida por tramos de congestión; si no, la ruta del recorrido.
    // Las capas apagadas no se dibujan: sin «Recorridos alternativos» solo va
    // la recomendada; sin «Congestión», la ruta va de un color; sin «Tiempos de
    // semáforo», no se marcan semáforos.
    final visibles = alternativasVisibles;
    final RutaPropuesta? ruta = eligiendoAlternativa
        ? (visibles.isEmpty ? null : visibles[elegidaVisible])
        : rutaEnMapa;
    final proximo = capaSemaforos ? semaforoVivo : null;
    SemaforoMapa? destacado;
    final semaforos = <SemaforoMapa>[
      if (capaSemaforos)
        for (final s in ruta?.semaforos ?? const <SemaforoEnRuta>[])
          if (s.punto != null) SemaforoMapa(s.id, s.punto!),
    ];
    if (proximo != null && proximo.id.isNotEmpty) {
      for (final s in semaforos) {
        if (s.id == proximo.id) destacado = s;
      }
    }
    final vehiculo = enVivo && !viaje!.esGps ? viaje!.posicion : null;
    final datos = DatosMapa(
      control: mapa,
      centro:
          miUbicacion?.punto ?? ruta?.paradas.first.punto ?? plazaDeArmas.punto,
      paradas: [
        if (ruta != null)
          for (var i = 0; i < ruta.paradas.length; i++)
            ParadaMapa(
              ruta.paradas[i].punto,
              i == 0 ? 'A' : (i == ruta.paradas.length - 1 ? 'B' : '$i'),
              extremo: i == 0 || i == ruta.paradas.length - 1,
            )
        else if (destinoMapa != null)
          ParadaMapa(destinoMapa!.punto, 'B', extremo: true),
      ],
      trazados: eligiendoAlternativa
          ? [for (final a in visibles) a.trazado]
          : [?ruta?.trazado],
      elegida: eligiendoAlternativa ? elegidaVisible : 0,
      tramosElegida: [
        if (capaCongestion)
          for (final t in ruta?.trafico ?? const <TramoTrafico>[])
            TramoColor(t.trazado, t.nivel.color),
      ],
      paleta: ProponerRutaPageEstado.ultimaPaleta,
      alTocar: tocarMapa,
      semaforos: semaforos,
      posicion: vehiculo != null
          ? MarcadorPosicion(vehiculo, vehiculo: true)
          : marcadorUsuario,
      proximo: destacado,
      colorProximo: fase < 0 ? '#8A909B' : _hexFase[fase],
      alInteractuar: dejarDeSeguir,
      zoom: 16,
      inclinacion: MapaLowPoly.inclinacionConduccion,
      // Brújula y atribución van a la izquierda, sobre el panel de recorrido y
      // el botón de capas, para que no queden detrás de ellos.
      margenInferior: 270,
    );
    return KeyedSubtree(
      key: const Key('main-map'),
      child: (widget.constructorMapa ?? MapaLowPoly.new)(datos),
    );
  }

  /// Indicador del encabezado: cómo se comparte la ubicación. Tocarlo abre la
  /// hoja para cambiarlo.
  Widget indicadorUbicacion() {
    final pref = preferencia;
    final (icono, texto) = switch ((pref, permiso)) {
      (null, _) => (Icons.location_searching_rounded, 'Ubicación'),
      (final p?, _) when !p.activa => (
        Icons.location_off_outlined,
        'Sin ubicación',
      ),
      (_, final r?) when !r.concedido => (
        Icons.location_disabled_outlined,
        'Sin permiso',
      ),
      (_, ResultadoPermiso.soloAproximado) => (
        Icons.blur_circular_rounded,
        '≈ ${PreferenciaUbicacion.textoRango(math.max(pref!.rangoM, rangoSistemaAproximadoM))}',
      ),
      (final p?, _) => (
        p.exacta ? Icons.gps_fixed_rounded : Icons.blur_circular_rounded,
        p.etiqueta,
      ),
    };
    return Semantics(
      button: true,
      label: 'Ubicación: $texto. Toca para cambiarla.',
      child: InkWell(
        key: const Key('location-chip'),
        borderRadius: BorderRadius.circular(8),
        onTap: () => cambiarUbicacion(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icono, color: subdued, size: 13),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  texto,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: subdued, fontSize: 11),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Vuelve a centrar la cámara (ver [recentrar]). Relleno mientras sigue al
  /// usuario, de contorno cuando el usuario movió el mapa.
  Widget botonRecentrar() => Material(
    color: surface,
    shape: const CircleBorder(side: BorderSide(color: Color(0xFF454A53))),
    child: IconButton(
      key: const Key('recenter'),
      tooltip: 'Recentrar el mapa',
      onPressed: recentrar,
      icon: Icon(
        siguiendo
            ? Icons.my_location_rounded
            : Icons.location_searching_rounded,
        color: yellow,
        size: 20,
      ),
    ),
  );

  /// Estilo común de las tarjetas: fondo oscuro, borde y sombra suave.
  BoxDecoration cardDecoration({Color border = const Color(0xFF454A53)}) =>
      BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      );

  /// Panel «Próximo semáforo»: luces, nombre del cruce, cambio que viene y
  /// segundos que faltan.
  Widget trafficLight() => Container(
    key: const Key('traffic-panel'),
    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
    decoration: cardDecoration(border: signalColor.withValues(alpha: .35)),
    child: Row(
      children: [
        Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: const Color(0xFF0E1117),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Column(
            children: List.generate(
              3,
              (i) => Container(
                width: 9,
                height: 9,
                margin: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: fase == [2, 1, 0][i]
                      ? signalColor
                      : const Color(0xFF343943),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'PRÓXIMO SEMÁFORO',
                style: TextStyle(
                  color: subdued,
                  fontSize: 8,
                  letterSpacing: .8,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                nombreSemaforo,
                key: const Key('traffic-name'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                cambioSemaforo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: signalColor, fontSize: 10),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Column(
          children: [
            Text(
              textoSegundos,
              key: const Key('traffic-seconds'),
              style: TextStyle(
                color: signalColor,
                fontSize: 30,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              semaforoVivo?.exacto == false ? 'estimado' : 'para cambiar',
              style: const TextStyle(color: subdued, fontSize: 8),
            ),
          ],
        ),
      ],
    ),
  );

  /// Interruptor «Simular recorrido» de las rutas propuestas: con él, un
  /// vehículo de la simulación hace el recorrido de A a B en vez del GPS. No se
  /// cambia con un recorrido en curso.
  Widget interruptorSimular() => SizedBox(
    height: 34,
    child: Row(
      children: [
        const Icon(Icons.directions_car_outlined, color: subdued, size: 16),
        const SizedBox(width: 8),
        const Expanded(
          child: Text(
            'Simular recorrido',
            style: TextStyle(fontSize: 11, color: subdued),
          ),
        ),
        Transform.scale(
          scale: .7,
          alignment: Alignment.centerRight,
          child: Switch(
            key: const Key('simulate-route'),
            value: simularPropuesta,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onChanged: navigating
                ? null
                : (v) => setState(() => simularPropuesta = v),
          ),
        ),
      ],
    ),
  );

  /// Texto de una velocidad: «3x».
  static String textoVelocidad(double v) =>
      '${v == v.roundToDouble() ? v.round() : v}x';

  /// Fila «Ajustes de simulación» con la velocidad y el horario vigentes. Al
  /// tocarla abre el panel para cambiarlos; durante un recorrido quedan fijos.
  Widget filaAjustesSim() {
    final a = ajustesSim!;
    final resumen = reiniciandoSim
        ? 'Reiniciando…'
        : '${textoVelocidad(a.velocidad)} · ${horarioActual.nombre}';
    return InkWell(
      key: const Key('sim-settings'),
      onTap: navigating ? null : abrirAjustesSim,
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        height: 30,
        child: Row(
          children: [
            const Icon(Icons.tune_rounded, color: subdued, size: 16),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Ajustes de simulación',
                style: TextStyle(fontSize: 11, color: subdued),
              ),
            ),
            Text(
              resumen,
              key: const Key('sim-settings-summary'),
              style: const TextStyle(fontSize: 11, color: yellow),
            ),
            Icon(
              navigating
                  ? Icons.lock_outline_rounded
                  : Icons.chevron_right_rounded,
              color: subdued,
              size: 16,
            ),
          ],
        ),
      ),
    );
  }

  /// Panel «Ajustes de simulación»: velocidad (1x, 3x, 5x) y horario (valle,
  /// punta mañana, punta tarde). Los cambios se aplican al instante; el de
  /// horario reinicia la simulación por unos segundos.
  Future<void> abrirAjustesSim() => showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xFF1C2027),
    builder: (hoja) => ValueListenableBuilder<int>(
      // La hoja se redibuja cada vez que cambian los ajustes de la página.
      valueListenable: ajustesCambiaron,
      builder: (hoja, _, _) {
        void cambiar({double? velocidad, HorarioSimulacion? horario}) =>
            unawaited(
              cambiarAjustesSim(velocidad: velocidad, horario: horario),
            );
        final a = ajustesSim;
        Widget titulo(String t) => Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Text(t, style: const TextStyle(fontSize: 12, color: subdued)),
        );
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Ajustes de simulación',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Se aplican a la simulación completa. Durante un recorrido '
                  'quedan fijos.',
                  style: TextStyle(fontSize: 11, color: subdued),
                ),
                titulo('Velocidad'),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final v in velocidadesSimulacion)
                      ChoiceChip(
                        key: Key('velocidad-${v.round()}'),
                        label: Text(textoVelocidad(v)),
                        selected: a?.velocidad == v,
                        onSelected: a == null
                            ? null
                            : (_) => cambiar(velocidad: v),
                      ),
                  ],
                ),
                titulo('Horario'),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final h in horariosSimulacion)
                      ChoiceChip(
                        key: Key('horario-${h.id}'),
                        label: Text(h.nombre),
                        selected: horarioElegido == h.id,
                        onSelected: a == null || reiniciandoSim
                            ? null
                            : (_) => cambiar(horario: h),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  reiniciandoSim
                      ? 'Reiniciando la simulación con el nuevo horario…'
                      : horarioActual.nota,
                  key: const Key('sim-settings-note'),
                  style: const TextStyle(fontSize: 11, color: subdued),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    key: const Key('sim-settings-close'),
                    onPressed: () => Navigator.pop(hoja),
                    child: const Text('Listo'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );

  /// Kilómetros con coma decimal, como se escribe en Chile (4,2).
  static String _km(double valor) =>
      valor.toStringAsFixed(1).replaceAll('.', ',');

  static Color _colorHex(String hex) =>
      Color(int.parse('FF${hex.substring(1)}', radix: 16));

  /// Panel que reemplaza a los controles de recorrido mientras se elige entre
  /// las rutas hacia el punto tocado en el mapa: minutos según la simulación,
  /// kilómetros con tráfico de cada una y por qué se recomienda la primera.
  Widget panelAlternativas() {
    final destino = destinoMapa!;
    final visibles = alternativasVisibles;
    final elegida = visibles.isEmpty ? null : visibles[elegidaVisible];
    final ocultas = alternativasMapa.length - visibles.length;
    return Container(
      key: const Key('alternatives-panel'),
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 12),
      decoration: cardDecoration(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.alt_route_rounded, color: yellow, size: 19),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Hacia ${destino.nombre}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                key: const Key('close-alternatives'),
                tooltip: 'Cerrar',
                onPressed: cerrarAlternativas,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close, size: 18, color: subdued),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BotonHoraSalida(hora: horaViaje, alCambiar: cambiarHoraViaje),
                if (calculandoAlternativas)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 10),
                    child: LinearProgressIndicator(minHeight: 2, color: yellow),
                  ),
                if (avisoAlternativas != null)
                  Text(
                    avisoAlternativas!,
                    key: const Key('alternatives-error'),
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFFFF7773),
                    ),
                  ),
                for (var i = 0; i < visibles.length; i++) filaAlternativa(i),
                if (ocultas > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      ocultas == 1
                          ? '1 alternativa oculta: activa «Recorridos alternativos» en Capas'
                          : '$ocultas alternativas ocultas: activa «Recorridos alternativos» en Capas',
                      key: const Key('alternatives-hidden'),
                      style: const TextStyle(fontSize: 10, color: subdued),
                    ),
                  ),
                if (elegida != null) ...[
                  const SizedBox(height: 7),
                  Text(
                    razonAlternativa(elegida),
                    key: const Key('alternatives-reason'),
                    style: const TextStyle(fontSize: 10, color: subdued),
                  ),
                  if (capaCongestion && elegida.trafico.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    leyendaTrafico(),
                  ],
                  const SizedBox(height: 9),
                  SizedBox(
                    height: 40,
                    child: FilledButton.icon(
                      key: const Key('use-alternative'),
                      onPressed: usarAlternativa,
                      style: FilledButton.styleFrom(
                        backgroundColor: yellow,
                        foregroundColor: const Color(0xFF161A21),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: const Icon(Icons.check, size: 17),
                      label: const Text(
                        'Usar esta ruta',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Una alternativa: nombre, distancia, kilómetros congestionados según la
  /// simulación y minutos estimados. Tocarla la deja elegida en el mapa.
  Widget filaAlternativa(int i) {
    final r = alternativasVisibles[i];
    final activa = i == elegidaVisible;
    final hayRecomendada = alternativasVisibles.any((a) => a.recomendada);
    final nombre = r.recomendada
        ? 'Recomendada'
        : hayRecomendada
        ? 'Alternativa $i'
        : 'Ruta ${i + 1}';
    final congestion = r.trafico.isEmpty ? null : r.kmCongestionados;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Material(
        color: activa ? yellow.withValues(alpha: .12) : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: activa ? yellow : const Color(0xFF454A53)),
        ),
        child: InkWell(
          key: Key('map-alternative-$i'),
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => alternativaElegida = i),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nombre,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: activa ? yellow : Colors.white,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          if (r.salida != null)
                            'Sal a las ${HoraViaje.hhmm(r.salida!)}',
                          '${_km(r.distanciaKm)} km',
                          if (congestion != null)
                            congestion < 0.05
                                ? 'sin tramos congestionados'
                                : '${_km(congestion)} km con tráfico',
                        ].join(' · '),
                        style: const TextStyle(fontSize: 10, color: subdued),
                      ),
                    ],
                  ),
                ),
                Text(
                  '${r.minutos.round()} min',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: activa ? yellow : Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Por qué conviene (o no) la alternativa elegida, según la simulación.
  String razonAlternativa(RutaPropuesta r) {
    final e = r.estimacion;
    if (e == null) {
      // De noche (22:00–06:00 en días hábiles) la simulación no tiene franja.
      return 'La simulación no tiene datos para esa hora: minutos sin '
          'tráfico. Elige otra hora de salida para compararlas con tráfico.';
    }
    if (r.motivo.isNotEmpty) return r.motivo;
    final mejor = alternativasMapa.firstWhere(
      (a) => a.recomendada,
      orElse: () => alternativasMapa.first,
    );
    final diferencia = (r.minutos - mejor.minutos).round();
    return 'Simulación, ${e.franjaNombre.toLowerCase()}: '
        '${diferencia <= 0 ? 'demora casi lo mismo que la recomendada' : '$diferencia min más que la recomendada'}.';
  }

  /// Colores de la ruta elegida en el mapa.
  Widget leyendaTrafico() => Wrap(
    key: const Key('traffic-legend'),
    spacing: 12,
    runSpacing: 4,
    children: [
      for (final (nivel, nombre) in const [
        (NivelTrafico.fluido, 'Fluido'),
        (NivelTrafico.moderado, 'Moderado'),
        (NivelTrafico.congestionado, 'Congestionado'),
      ])
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 14,
              height: 4,
              decoration: BoxDecoration(
                color: _colorHex(nivel.color),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 4),
            Text(nombre, style: const TextStyle(fontSize: 9, color: subdued)),
          ],
        ),
    ],
  );

  /// Controles inferiores: selector de recorrido (destinos demo o de la
  /// simulación, más las rutas propuestas marcadas con ★), botón para proponer
  /// una ruta, tiempo estimado y botón Iniciar / Finalizar.
  Widget routeControls() => Container(
    key: const Key('route-controls'),
    padding: const EdgeInsets.all(12),
    decoration: cardDecoration(),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            const Icon(Icons.near_me_outlined, color: yellow, size: 19),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  key: const Key('route-selector'),
                  value: route,
                  isExpanded: true,
                  isDense: true,
                  dropdownColor: const Color(0xFF20242C),
                  style: const TextStyle(fontSize: 12, color: Colors.white),
                  items: [
                    // Recorridos de demostración, solo si están activados en
                    // «Configuración».
                    if (recorridosDemo && destinos != null)
                      for (final d in destinos!)
                        DropdownMenuItem(
                          value: d.ruta,
                          child: Text(
                            '${d.nombre} · ${d.distanciaKm.toStringAsFixed(1).replaceAll('.', ',')} km',
                          ),
                        )
                    else if (recorridosDemo) ...const [
                      DropdownMenuItem(
                        value: 0,
                        child: Text('Bustamante · 4,8 km'),
                      ),
                      DropdownMenuItem(
                        value: 1,
                        child: Text('Forestal · 6,2 km'),
                      ),
                    ],
                    for (var i = 0; i < propuestas.length; i++)
                      DropdownMenuItem(
                        value: primeraPropuesta + i,
                        child: Text(
                          '★ ${propuestas[i].nombre} · ${propuestas[i].distanciaKm.toStringAsFixed(1).replaceAll('.', ',')} km',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) {
                    if (navigating) alternarRecorrido();
                    setState(() => route = value!);
                    recentrar();
                  },
                ),
              ),
            ),
            IconButton(
              key: const Key('propose-route'),
              tooltip: 'Proponer ruta',
              onPressed: proponerRuta,
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 32, height: 28),
              icon: const Icon(Icons.add_road_rounded, color: yellow, size: 19),
            ),
          ],
        ),
        if (propuesta != null) interruptorSimular(),
        if (ajustesSim != null && proximoSimulado) filaAjustesSim(),
        const SizedBox(height: 7),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            navigating
                ? (!enVivo
                      ? 'Recorrido en curso · Demo'
                      : viaje!.esGps
                      ? 'Recorrido en curso · GPS en vivo'
                      : 'Recorrido en curso · Simulación en vivo')
                : propuesta != null
                ? 'Desde ${propuesta!.paradas.first.nombre} · ${propuesta!.minutos.round()} min'
                : 'Desde Plaza de Armas · ${(distance * 2.5).round()} min',
            style: const TextStyle(fontSize: 10, color: subdued),
          ),
        ),
        const SizedBox(height: 9),
        SizedBox(
          width: double.infinity,
          height: 42,
          child: FilledButton.icon(
            onPressed: alternarRecorrido,
            style: FilledButton.styleFrom(
              backgroundColor: yellow,
              foregroundColor: const Color(0xFF161A21),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            icon: Icon(
              navigating
                  ? Icons.stop_circle_outlined
                  : Icons.navigation_outlined,
              size: 17,
            ),
            label: Text(
              navigating ? 'Finalizar recorrido' : 'Iniciar recorrido',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Vista «Configuración», que se abre con el engranaje del encabezado. Aquí se
/// activan los recorridos de demostración, que ya no aparecen al abrir la app.
class ConfiguracionPage extends StatefulWidget {
  const ConfiguracionPage({
    super.key,
    required this.recorridosDemo,
    required this.alCambiarRecorridosDemo,
    this.bloqueado = false,
    this.conSimulacion = false,
  });

  final bool recorridosDemo;
  final ValueChanged<bool> alCambiarRecorridosDemo;

  /// Hay un recorrido en curso: los ajustes quedan fijos hasta finalizarlo.
  final bool bloqueado;

  /// La simulación responde: los recorridos de demostración son sus destinos.
  final bool conSimulacion;

  @override
  State<ConfiguracionPage> createState() => _ConfiguracionPageState();
}

class _ConfiguracionPageState extends State<ConfiguracionPage> {
  late bool recorridosDemo = widget.recorridosDemo;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Configuración')),
    body: ListView(
      key: const Key('settings-page'),
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text(
            'RECORRIDOS',
            style: TextStyle(fontSize: 11, color: subdued, letterSpacing: .8),
          ),
        ),
        SwitchListTile(
          key: const Key('demo-routes-switch'),
          secondary: const Icon(Icons.route_outlined, color: yellow),
          title: const Text('Recorridos de demostración'),
          subtitle: Text(
            widget.bloqueado
                ? 'Finaliza el recorrido en curso para cambiarlo'
                : widget.conSimulacion
                ? 'Destinos de la simulación de Las Condes y Providencia, '
                      'para probar la app sin moverte'
                : 'Sin conexión con la simulación: dos recorridos de '
                      'ejemplo con datos fijos',
            style: const TextStyle(fontSize: 12, color: subdued),
          ),
          value: recorridosDemo,
          onChanged: widget.bloqueado
              ? null
              : (v) {
                  setState(() => recorridosDemo = v);
                  widget.alCambiarRecorridosDemo(v);
                },
        ),
      ],
    ),
  );
}
