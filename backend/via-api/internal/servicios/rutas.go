package servicios

import (
	"context"
	"fmt"
	"log/slog"
	"math"
	"sort"
	"strings"
	"time"

	"via/backend/internal/dominio"
	"via/backend/internal/geo"
)

// MaxParadas: origen, hasta tres paradas intermedias y destino.
const MaxParadas = 5

// Rutas calcula rutas en auto, les agrega los semáforos por los que pasan y,
// si hay tabla de tiempos, estima cuánto demoran a la hora pedida y recomienda una.
type Rutas struct {
	enrutador Enrutador
	nav       *Navegacion
	estimador EstimadorRutas
}

// NuevasRutas crea el servicio.
func NuevasRutas(e Enrutador, nav *Navegacion) *Rutas { return &Rutas{enrutador: e, nav: nav} }

// ConEstimador activa las recomendaciones según la hora.
func (r *Rutas) ConEstimador(est EstimadorRutas) *Rutas {
	r.estimador = est
	return r
}

// Calcular rutas entre las paradas para salir ahora.
func (r *Rutas) Calcular(ctx context.Context, paradas []geo.Punto, alternativas bool) ([]dominio.Ruta, error) {
	return r.CalcularEn(ctx, paradas, alternativas, time.Now())
}

// CalcularEn calcula rutas entre las paradas para salir en `momento`. Con tabla
// de tiempos y datos para esa hora, las ordena por duración estimada y marca la
// recomendada; si no, quedan como las entrega el enrutador (la más rápida a
// flujo libre primero).
func (r *Rutas) CalcularEn(ctx context.Context, paradas []geo.Punto, alternativas bool,
	momento time.Time) ([]dominio.Ruta, error) {
	rutas, err := r.calcular(ctx, paradas, alternativas)
	if err != nil {
		return nil, err
	}
	r.recomendar(rutas, momento)
	return rutas, nil
}

// CalcularParaLlegar calcula rutas para llegar a las `llegada` (como «Llegar a
// las» en un navegador). Cada ruta se estima a la hora en que habría que salir
// y trae esa hora en Salida; la recomendada es la que permite salir más tarde.
func (r *Rutas) CalcularParaLlegar(ctx context.Context, paradas []geo.Punto, alternativas bool,
	llegada time.Time) ([]dominio.Ruta, error) {
	rutas, err := r.calcular(ctx, paradas, alternativas)
	if err != nil {
		return nil, err
	}
	r.recomendarParaLlegar(rutas, llegada)
	return rutas, nil
}

// calcular: rutas del enrutador (más los desvíos) con sus semáforos, sin estimar.
func (r *Rutas) calcular(ctx context.Context, paradas []geo.Punto, alternativas bool) ([]dominio.Ruta, error) {
	if len(paradas) < 2 || len(paradas) > MaxParadas {
		return nil, fmt.Errorf("%w: se necesitan entre 2 y %d paradas", dominio.ErrInvalido, MaxParadas)
	}
	for i, p := range paradas {
		if !p.Valido() {
			return nil, fmt.Errorf("%w: la parada %d no tiene coordenadas válidas", dominio.ErrInvalido, i+1)
		}
	}
	rutas, err := r.enrutador.Rutas(ctx, paradas, alternativas)
	if err != nil {
		return nil, err
	}
	if alternativas && len(paradas) == 2 {
		rutas = r.completarAlternativas(ctx, paradas[0], paradas[1], rutas)
	}
	for i := range rutas {
		en, err := r.nav.SemaforosEnRuta(ctx, geo.NuevaPolilinea(geo.DesdeLatLon(rutas[i].Trazado)))
		if err != nil {
			// Sin proveedor de tráfico la ruta sigue sirviendo, solo sin semáforos.
			slog.Warn("ruta sin semáforos: proveedor de tráfico no disponible", "error", err)
			en = nil
		}
		if en == nil {
			en = []dominio.SemaforoEnRuta{}
		}
		rutas[i].Semaforos = en
	}
	return rutas, nil
}

// recomendar estima cada ruta para salir en `momento`, las ordena de menor a
// mayor duración y marca la primera.
func (r *Rutas) recomendar(rutas []dominio.Ruta, momento time.Time) {
	if r.estimador == nil {
		return
	}
	r.ordenar(rutas, func(i int) (dominio.TramoEstimado, bool) {
		return r.estimador.Estimar(geo.DesdeLatLon(rutas[i].Trazado), momento)
	}, nil)
}

// recomendarParaLlegar: como recomendar, pero cada ruta se estima a la hora en
// que hay que salir para llegar a las `llegada`, y esa hora queda en Salida.
// Sin tabla o sin datos para esa hora, la salida sale de la duración del enrutador.
func (r *Rutas) recomendarParaLlegar(rutas []dominio.Ruta, llegada time.Time) {
	for i := range rutas {
		s := salidaPara(llegada, rutas[i].DuracionMin)
		rutas[i].Salida = &s
	}
	if r.estimador == nil {
		return
	}
	salidas := make([]time.Time, len(rutas))
	ordenada := r.ordenar(rutas, func(i int) (dominio.TramoEstimado, bool) {
		tramo, salida, ok := r.estimarParaLlegar(rutas[i], llegada)
		salidas[i] = salida
		return tramo, ok
	}, func(i int, ru *dominio.Ruta) {
		s := salidas[i]
		ru.Salida = &s
	})
	if ordenada {
		rutas[0].Motivo += fmt.Sprintf(" Para llegar a las %s, sal a las %s.",
			llegada.In(zonaSantiago).Format("15:04"), rutas[0].Salida.In(zonaSantiago).Format("15:04"))
	}
}

// zonaSantiago: las horas que se escriben en los textos para el usuario (la app
// envía las horas en UTC).
var zonaSantiago = func() *time.Location {
	if z, err := time.LoadLocation("America/Santiago"); err == nil {
		return z
	}
	return time.FixedZone("CLT", -3*3600)
}()

// estimarParaLlegar busca la hora de salida de una ruta para llegar a las
// `llegada`. La duración depende de la franja de la salida, así que se itera:
// se estima, se recalcula la salida y se repite hasta que la franja no cambia.
// Si oscila en el borde de dos franjas se usa la más lenta, para llegar a tiempo.
func (r *Rutas) estimarParaLlegar(ru dominio.Ruta, llegada time.Time) (dominio.TramoEstimado, time.Time, bool) {
	pts := geo.DesdeLatLon(ru.Trazado)
	salida := salidaPara(llegada, ru.DuracionMin)
	var vistos []dominio.TramoEstimado
	for k := 0; k < 4; k++ {
		t, ok := r.estimador.Estimar(pts, salida)
		if !ok || t.TotalM <= 0 {
			return dominio.TramoEstimado{}, time.Time{}, false
		}
		if n := len(vistos); n > 0 && vistos[n-1].Franja == t.Franja {
			return t, salidaPara(llegada, estimar(ru, t).DuracionMin), true
		}
		vistos = append(vistos, t)
		salida = salidaPara(llegada, estimar(ru, t).DuracionMin)
	}
	peor := vistos[0]
	for _, t := range vistos[1:] {
		if estimar(ru, t).DuracionMin > estimar(ru, peor).DuracionMin {
			peor = t
		}
	}
	return peor, salidaPara(llegada, estimar(ru, peor).DuracionMin), true
}

// salidaPara: hora de salida (al minuto, hacia antes) para llegar a las `llegada`
// en `minutos`.
func salidaPara(llegada time.Time, minutos float64) time.Time {
	s := llegada.Add(-time.Duration(minutos * float64(time.Minute)))
	return s.Add(-time.Duration(s.Second())*time.Second - time.Duration(s.Nanosecond()))
}

// ordenar estima cada ruta con `estimarRuta`, guarda la estimación y los tramos
// de tráfico (y lo que agregue `despues`), las ordena de menor a mayor duración
// y marca la primera como recomendada. Si alguna ruta no tiene datos para su
// hora no se cambia nada y devuelve false.
func (r *Rutas) ordenar(rutas []dominio.Ruta, estimarRuta func(i int) (dominio.TramoEstimado, bool),
	despues func(i int, ru *dominio.Ruta)) bool {
	if len(rutas) == 0 {
		return false
	}
	estimaciones := make([]*dominio.EstimacionRuta, len(rutas))
	trafico := make([][]dominio.TramoTrafico, len(rutas))
	for i := range rutas {
		tramo, ok := estimarRuta(i)
		if !ok || tramo.TotalM <= 0 {
			return false // sin datos para esa hora: no se recomienda nada
		}
		estimaciones[i] = estimar(rutas[i], tramo)
		trafico[i] = tramosDeTrafico(rutas[i].Trazado, tramo.Niveles)
	}
	for i := range rutas {
		rutas[i].Estimacion = estimaciones[i]
		rutas[i].Trafico = trafico[i]
		if despues != nil {
			despues(i, &rutas[i])
		}
	}
	sort.SliceStable(rutas, func(i, j int) bool {
		return rutas[i].Estimacion.DuracionMin < rutas[j].Estimacion.DuracionMin
	})
	rutas[0].Recomendada = true
	rutas[0].Motivo = motivo(rutas)
	return true
}

// estimar combina lo que la tabla sabe del trazado con la duración del enrutador.
//
// Dentro del eje simulado se usa el tiempo de la simulación. Fuera no hay datos:
// se toma la duración del enrutador (flujo libre), repartida por distancia, por el
// índice de congestión de la franja (calle típica del eje). Así una ruta no parece más
// rápida solo por salirse de la zona con datos. El control adaptativo solo cambia
// el tramo dentro del eje.
func estimar(ruta dominio.Ruta, tramo dominio.TramoEstimado) *dominio.EstimacionRuta {
	cobertura := math.Min(1, tramo.CubiertoM/tramo.TotalM)
	indice := math.Max(1, tramo.IndiceCongestion)
	fuera := ruta.DuracionMin * 60 * (1 - cobertura) * indice
	actual := (tramo.SegActual + fuera) / 60
	adaptativo := (tramo.SegAdaptativo + fuera) / 60
	return &dominio.EstimacionRuta{
		Franja:                tramo.Franja,
		FranjaNombre:          tramo.FranjaNombre,
		DuracionMin:           redondear(actual, 1),
		DuracionAdaptativoMin: redondear(adaptativo, 1),
		AhorroAdaptativoMin:   redondear(actual-adaptativo, 1),
		Cobertura:             redondear(cobertura, 2),
		Fuente:                "simulacion",
	}
}

// tramosDeTrafico une los segmentos consecutivos del trazado con el mismo nivel
// de congestión. Cada tramo comparte su primer punto con el último del anterior,
// para que la línea se dibuje sin cortes.
func tramosDeTrafico(trazado [][2]float64, niveles []string) []dominio.TramoTrafico {
	if len(niveles) == 0 || len(niveles) != len(trazado)-1 {
		return nil
	}
	var tramos []dominio.TramoTrafico
	for i, nivel := range niveles {
		if n := len(tramos); n > 0 && tramos[n-1].Nivel == nivel {
			tramos[n-1].Trazado = append(tramos[n-1].Trazado, trazado[i+1])
			continue
		}
		tramos = append(tramos, dominio.TramoTrafico{
			Nivel: nivel, Trazado: [][2]float64{trazado[i], trazado[i+1]},
		})
	}
	return tramos
}

// motivo explica en una frase por qué se recomienda la primera ruta.
func motivo(rutas []dominio.Ruta) string {
	mejor := rutas[0].Estimacion
	texto := fmt.Sprintf("La más rápida en %s: %.0f min", strings.ToLower(mejor.FranjaNombre), mejor.DuracionMin)
	if len(rutas) > 1 {
		if dif := rutas[1].Estimacion.DuracionMin - mejor.DuracionMin; dif >= 1 {
			texto += fmt.Sprintf(", %.0f min menos que la siguiente", dif)
		} else {
			texto += "; la siguiente demora casi lo mismo"
		}
	}
	texto += "."
	if mejor.Cobertura < 0.2 {
		texto += " Estimación con pocos datos: casi toda la ruta va fuera del eje simulado."
	}
	return texto
}

func redondear(x float64, decimales int) float64 {
	f := math.Pow(10, float64(decimales))
	return math.Round(x*f) / f
}
