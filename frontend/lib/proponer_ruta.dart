import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import 'hora_salida.dart';
import 'tema.dart';
import 'mapa_low_poly.dart';
import 'recientes.dart';
import 'rutas_osm.dart';

/// Estado que se recuerda entre aperturas de la pantalla mientras la app
/// esté abierta.
abstract final class ProponerRutaPageEstado {
  /// Paleta elegida la última vez.
  static PaletaMapa ultimaPaleta = PaletaMapa.noche;

  /// Vuelve a la paleta por defecto (para las pruebas).
  static void reiniciarPaleta() => ultimaPaleta = PaletaMapa.noche;
}

/// Pantalla donde el usuario arma su propia ruta: elige origen y destino
/// (buscando o tocando el mapa 3D low poly), compara las alternativas
/// y devuelve la elegida con `Navigator.pop`. El origen parte en la ubicación
/// del usuario si se conoce.
class ProponerRutaPage extends StatefulWidget {
  const ProponerRutaPage({
    super.key,
    this.buscador,
    this.enrutador,
    this.constructorMapa,
    this.origen,
    this.posicion,
    this.historial,
  });

  /// Destinos recientes, los mismos de la lupa de la pantalla principal; null
  /// usa [HistorialDestinos.compartido].
  final HistorialDestinos? historial;

  /// Origen inicial; null usa Plaza de Armas. La pantalla principal pasa la
  /// ubicación del usuario cuando la conoce.
  final Lugar? origen;

  /// Dónde está el usuario, para dibujarlo en el mapa.
  final MarcadorPosicion? posicion;

  final BuscadorLugares? buscador;
  final Enrutador? enrutador;

  /// Mapa a usar; null usa [MapaLowPoly]. Las pruebas pasan uno falso.
  final ConstructorMapa? constructorMapa;
  @override
  State<ProponerRutaPage> createState() => _ProponerRutaPageState();
}

class _ProponerRutaPageState extends State<ProponerRutaPage> {
  // paradas: origen (A) y destino (B); null = aún sin elegir.
  // editando: índice de la parada que se llenará con la próxima búsqueda o
  // toque en el mapa. alternativas/elegida: rutas de OSRM y la seleccionada.
  late final buscador = widget.buscador ?? BuscadorLugares();
  late final enrutador = widget.enrutador ?? Enrutador();
  late final historial = widget.historial ?? HistorialDestinos.compartido;

  /// Búsqueda pendiente mientras se escribe (igual que la lupa: 400 ms sin
  /// escribir y al menos 3 letras).
  Timer? _espera;

  /// El usuario tocó una parada ya elegida para cambiarla: se muestran los
  /// recientes aunque la ruta esté calculada.
  bool cambiandoParada = false;
  final mapa = ControlMapa();

  PaletaMapa paleta = ProponerRutaPageEstado.ultimaPaleta;
  final texto = TextEditingController();
  late final paradas = <Lugar?>[widget.origen ?? plazaDeArmas, null];
  int editando = 1;
  List<Lugar> resultados = const [];
  List<RutaPropuesta> alternativas = const [];
  int elegida = 0;
  bool cargando = false;
  String? aviso;
  int _version = 0; // descarta respuestas de consultas ya reemplazadas

  /// Hora del viaje: la del teléfono salvo que el usuario elija otra.
  HoraViaje hora = const HoraViaje.ahora();

  /// Cambia la hora del viaje y, si ya hay origen y destino, recalcula.
  void cambiarHora(HoraViaje nueva) {
    setState(() => hora = nueva);
    if (!paradas.contains(null)) calcular();
  }

  /// Nombre de la posición [i] en la lista: «origen» o «destino».
  String etiqueta(int i) => i == 0 ? 'origen' : 'destino';

  /// Kilómetros con coma decimal, como se escribe en Chile (4,2).
  static String km(double valor) =>
      valor.toStringAsFixed(1).replaceAll('.', ',');

  @override
  void dispose() {
    _espera?.cancel();
    texto.dispose();
    super.dispose();
  }

  /// Aplica un cambio a las paradas e invalida todo lo que dependía de ellas:
  /// rutas calculadas, resultados de búsqueda, avisos y consultas en curso.
  void cambiarParadas(VoidCallback cambio) => setState(() {
    cambio();
    _version++;
    alternativas = const [];
    resultados = const [];
    aviso = null;
  });

  /// Asigna [lugar] a la parada que se está editando, pasa a la siguiente
  /// vacía, centra el mapa y, si ya están todas, calcula la ruta.
  void fijar(Lugar lugar) {
    cambiarParadas(() {
      paradas[editando] = lugar;
      texto.clear();
      cambiandoParada = false;
      final pendiente = paradas.indexOf(null);
      if (pendiente >= 0) editando = pendiente;
    });
    mapa.mover(lugar.punto, 16);
    if (!paradas.contains(null)) calcular();
  }

  /// Busca mientras se escribe, con la misma regla que la lupa de la pantalla
  /// principal: tras 400 ms sin escribir y con al menos 3 letras. Con menos,
  /// se vuelven a ver los recientes.
  void alEscribir(String valor) {
    _espera?.cancel();
    if (valor.trim().length < 3) {
      _version++;
      setState(() {
        resultados = const [];
        aviso = null;
        cargando = false;
      });
      return;
    }
    setState(() {});
    _espera = Timer(const Duration(milliseconds: 400), buscar);
  }

  /// Lugar elegido de los resultados o de los recientes: entra al historial
  /// común y se fija en la parada que se edita.
  void elegirLugar(Lugar lugar) {
    historial.agregar(lugar);
    fijar(lugar);
  }

  /// Los recientes se muestran mientras se elige una parada y el campo está
  /// vacío (o tiene muy pocas letras para buscar).
  bool get muestraRecientes =>
      resultados.isEmpty &&
      aviso == null &&
      texto.text.trim().length < 3 &&
      (paradas.contains(null) || cambiandoParada);

  /// Busca el texto del campo y muestra los resultados.
  Future<void> buscar() async {
    _espera?.cancel();
    final consulta = texto.text.trim();
    if (consulta.isEmpty) return;
    final version = ++_version;
    setState(() => cargando = true);
    try {
      final lista = await buscador.buscar(consulta);
      if (!mounted || version != _version) return;
      setState(() {
        resultados = lista;
        aviso = lista.isEmpty
            ? 'Sin resultados para «$consulta» en Santiago'
            : null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => aviso = 'No se pudo buscar: revisa la conexión');
      }
    } finally {
      if (mounted) setState(() => cargando = false);
    }
  }

  /// Fija la parada en el punto tocado, con el nombre que entrega Nominatim.
  Future<void> tocarMapa(LatLng punto) async {
    final version = ++_version;
    setState(() => cargando = true);
    final lugar = await buscador.nombrar(punto);
    if (!mounted) return;
    setState(() => cargando = false);
    if (version == _version) fijar(lugar);
  }

  /// Pide las rutas a OSRM, deja elegida la más rápida y encuadra el mapa para
  /// que se vean todas las alternativas.
  Future<void> calcular() async {
    final version = ++_version;
    setState(() => cargando = true);
    try {
      final rutas = await enrutador.calcular(
        paradas.cast<Lugar>(),
        salida: hora.salida,
        llegada: hora.llegada,
      );
      if (!mounted || version != _version) return;
      setState(() {
        alternativas = rutas;
        elegida = 0;
      });
      mapa.encuadrar([for (final r in rutas) ...r.trazado]);
    } on ServicioMapaException catch (e) {
      if (mounted) setState(() => aviso = e.mensaje);
    } catch (_) {
      if (mounted) {
        setState(() => aviso = 'Sin conexión con el servicio de rutas');
      }
    } finally {
      if (mounted) setState(() => cargando = false);
    }
  }

  /// De arriba hacia abajo: origen y destino, búsqueda, resultados, mapa y
  /// panel con las alternativas y el botón.
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Proponer ruta', style: TextStyle(fontSize: 16)),
      backgroundColor: fondo,
    ),
    body: Column(
      children: [
        listaParadas(),
        campoBusqueda(),
        if (resultados.isNotEmpty) listaResultados(),
        if (muestraRecientes)
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: SingleChildScrollView(
              child: ListaRecientes(
                historial: historial,
                alElegir: elegirLugar,
              ),
            ),
          ),
        Expanded(
          child: Stack(
            children: [
              mapaLowPoly(),
              Positioned(top: 8, right: 8, child: selectorPaleta()),
              if (cargando)
                LinearProgressIndicator(minHeight: 2, color: acento),
            ],
          ),
        ),
        panelInferior(),
      ],
    ),
  );

  /// Origen (A) y destino (B). Tocar una la deja como la que se edita.
  Widget listaParadas() => Container(
    margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
    padding: const EdgeInsets.symmetric(vertical: 4),
    decoration: BoxDecoration(
      color: surface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: borde),
    ),
    child: Column(
      children: [
        for (var i = 0; i < paradas.length; i++)
          InkWell(
            key: Key('stop-$i'),
            onTap: () => setState(() {
              editando = i;
              cambiandoParada = true;
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                children: [
                  marcador(i, editando == i),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      paradas[i]?.nombre ?? 'Elige el ${etiqueta(i)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: paradas[i] == null ? subdued : textoPrincipal,
                        fontWeight: editando == i ? FontWeight.w700 : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );

  /// Círculo con la letra A o B; se usa en la lista y en el mapa.
  Widget marcador(int i, bool activo) {
    final extremo = i == 0 || i == paradas.length - 1;
    return Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: activo ? acento : elevada,
        border: Border.all(color: extremo ? acento : subdued, width: 1.5),
      ),
      child: Text(
        i == 0 ? 'A' : (i == paradas.length - 1 ? 'B' : '$i'),
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: activo ? sobreAcento : textoPrincipal,
        ),
      ),
    );
  }

  /// Campo de búsqueda. Busca al confirmar (Enter o lupa) y mientras se
  /// escribe, igual que la lupa de la pantalla principal.
  Widget campoBusqueda() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
    child: TextField(
      key: const Key('place-search'),
      controller: texto,
      textInputAction: TextInputAction.search,
      onChanged: alEscribir,
      onSubmitted: (_) => buscar(),
      style: const TextStyle(fontSize: 13),
      decoration: InputDecoration(
        isDense: true,
        hintText: 'Buscar ${etiqueta(editando)} en Santiago',
        hintStyle: TextStyle(fontSize: 12, color: subdued),
        filled: true,
        fillColor: surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: borde),
        ),
        suffixIcon: IconButton(
          key: const Key('place-search-button'),
          tooltip: 'Buscar',
          onPressed: buscar,
          icon: Icon(Icons.search, size: 18, color: acento),
        ),
      ),
    ),
  );

  /// Resultados de la búsqueda; tocar uno lo fija en la parada que se edita.
  Widget listaResultados() => ConstrainedBox(
    constraints: const BoxConstraints(maxHeight: 180),
    child: ListView(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      children: [
        for (final lugar in resultados)
          FilaLugar(lugar: lugar, alTocar: () => elegirLugar(lugar)),
      ],
    ),
  );

  /// Mapa 3D low poly con las alternativas (la elegida en amarillo) y las
  /// paradas. Tocarlo fija una parada.
  Widget mapaLowPoly() {
    final datos = DatosMapa(
      control: mapa,
      centro: (paradas.first ?? plazaDeArmas).punto,
      paradas: [
        for (var i = 0; i < paradas.length; i++)
          if (paradas[i] != null)
            ParadaMapa(
              paradas[i]!.punto,
              i == 0 ? 'A' : (i == paradas.length - 1 ? 'B' : '$i'),
              extremo: i == 0 || i == paradas.length - 1,
            ),
      ],
      trazados: [for (final r in alternativas) r.trazado],
      elegida: elegida,
      paleta: paleta,
      alTocar: tocarMapa,
      posicion: widget.posicion,
    );
    return (widget.constructorMapa ?? MapaLowPoly.new)(datos);
  }

  /// Botones para elegir la paleta del mapa.
  Widget selectorPaleta() => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: surface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: borde),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final p in PaletaMapa.todas)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 1),
            child: ChoiceChip(
              key: Key('palette-${p.id}'),
              label: Text(p.nombre, style: const TextStyle(fontSize: 10)),
              selected: paleta.id == p.id,
              selectedColor: acento,
              labelStyle: TextStyle(
                color: paleta.id == p.id ? sobreAcento : null,
              ),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onSelected: (_) => setState(
                () => paleta = ProponerRutaPageEstado.ultimaPaleta = p,
              ),
            ),
          ),
      ],
    ),
  );

  /// Panel inferior: aviso o ayuda, alternativas para elegir y el botón
  /// «Proponer ruta».
  Widget panelInferior() => Container(
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
    color: fondo,
    child: SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: BotonHoraSalida(hora: hora, alCambiar: cambiarHora),
          ),
          if (aviso != null || alternativas.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                aviso ??
                    'Busca o toca el mapa para fijar el ${etiqueta(editando)}',
                key: const Key('route-hint'),
                style: TextStyle(
                  fontSize: 11,
                  color: aviso != null ? colorError : subdued,
                ),
              ),
            ),
          if (alternativas.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < alternativas.length; i++)
                    ChoiceChip(
                      key: Key('alternative-$i'),
                      selected: elegida == i,
                      onSelected: (_) => setState(() => elegida = i),
                      selectedColor: acento,
                      labelStyle: TextStyle(
                        fontSize: 11,
                        color: elegida == i ? sobreAcento : null,
                      ),
                      label: Text(
                        '${alternativas[i].recomendada
                            ? 'Recomendada'
                            : i == 0
                            ? 'Más rápida'
                            : 'Alternativa $i'} · '
                        '${km(alternativas[i].distanciaKm)} km · '
                        '${alternativas[i].minutos.round()} min',
                      ),
                    ),
                ],
              ),
            ),
          // Por qué se recomienda y qué cambiaría con semáforos adaptativos,
          // según la simulación del eje para la hora de salida.
          if (alternativas.isNotEmpty &&
              (alternativas[elegida].estimacion != null ||
                  alternativas[elegida].salida != null))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                [
                  // La recomendada ya dice en su motivo a qué hora salir.
                  if (alternativas[elegida].salida != null &&
                      alternativas[elegida].motivo.isEmpty)
                    'Sal a las ${HoraViaje.hhmm(alternativas[elegida].salida!)}',
                  if (alternativas[elegida].motivo.isNotEmpty)
                    alternativas[elegida].motivo,
                  ?alternativas[elegida].estimacion?.resumen,
                ].join('\n'),
                key: const Key('route-estimate'),
                style: TextStyle(fontSize: 11, color: subdued),
              ),
            ),
          FilledButton.icon(
            key: const Key('confirm-route'),
            onPressed: alternativas.isEmpty
                ? null
                : () {
                    // El destino confirmado entra a los recientes, como al
                    // usar una ruta desde la lupa.
                    historial.agregar(paradas.last!);
                    Navigator.pop(context, alternativas[elegida]);
                  },
            style: FilledButton.styleFrom(
              backgroundColor: acento,
              foregroundColor: sobreAcento,
            ),
            icon: const Icon(Icons.check, size: 17),
            label: const Text(
              'Proponer ruta',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    ),
  );
}
