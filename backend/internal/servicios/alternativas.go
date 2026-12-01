package servicios

import (
	"context"
	"math"
	"sort"
	"sync"

	"via/backend/internal/dominio"
	"via/backend/internal/geo"
)

// OSRM casi nunca entrega alternativas en viajes urbanos cortos (en Las Condes y
// Providencia devuelve una sola ruta). Para ofrecer opciones que la tabla de la
// simulación pueda comparar, se piden rutas obligadas a pasar por un punto a un
// costado de la línea origen-destino: así salen por calles paralelas. Después se
// descartan las repetidas, las que dan vueltas y las demasiado largas.
const (
	MaxAlternativas  = 3   // rutas que se devuelven como máximo
	minLargoDesvioM  = 800 // bajo esta distancia en línea recta no se buscan desvíos
	maxRazonDesvio   = 1.5 // un desvío puede medir hasta 1,5 veces la ruta más corta
	consultasALaVez  = 4   // consultas simultáneas al enrutador (servidor público de OSRM)
	muestraM         = 25.0
	cercaM           = 30.0 // dos muestras a menos de esto se consideran la misma calle
	cruceM           = 15.0 // una ruta que vuelve a pasar a menos de esto de sí misma da vueltas
	similitudMax     = 0.75 // fracción compartida desde la que dos rutas son la misma
	minDesvioM       = 250.0
	maxDesvioCercaM  = 1200.0
	maxDesvioLejosM  = 2000.0
	desvioCerca      = 0.12 // distancia al costado, como fracción del largo en línea recta
	desvioIntermedio = 0.15
	desvioLejos      = 0.25
)

// Dónde se ponen los puntos de paso: fracción del camino (desde el origen) y
// distancia al costado (fracción del largo), a cada lado de la línea.
var desvios = []struct{ avance, costado float64 }{
	{0.50, desvioCerca}, {0.50, desvioLejos}, {0.33, desvioIntermedio}, {0.67, desvioIntermedio},
}

// completarAlternativas agrega desvíos hasta tener MaxAlternativas rutas. Si
// el enrutador falla en algún desvío, ese desvío simplemente no se ofrece.
func (r *Rutas) completarAlternativas(ctx context.Context, a, b geo.Punto, rutas []dominio.Ruta) []dominio.Ruta {
	if len(rutas) == 0 || len(rutas) >= MaxAlternativas {
		return rutas
	}
	vias := puntosDeDesvio(a, b)
	if len(vias) == 0 {
		return rutas
	}
	candidatas := make([][]dominio.Ruta, len(vias))
	turnos := make(chan struct{}, consultasALaVez)
	var wg sync.WaitGroup
	for i, v := range vias {
		wg.Add(1)
		go func(i int, v geo.Punto) {
			defer wg.Done()
			turnos <- struct{}{}
			defer func() { <-turnos }()
			if rs, err := r.enrutador.Rutas(ctx, []geo.Punto{a, v, b}, false); err == nil {
				candidatas[i] = rs
			}
		}(i, v)
	}
	wg.Wait()

	var todas []dominio.Ruta
	for _, rs := range candidatas {
		todas = append(todas, rs...)
	}
	// Primero las más cortas en tiempo: si dos desvíos se parecen, queda el mejor.
	sort.SliceStable(todas, func(i, j int) bool { return todas[i].DuracionMin < todas[j].DuracionMin })

	masCorta := rutas[0].DistanciaKm
	for _, ru := range rutas {
		masCorta = math.Min(masCorta, ru.DistanciaKm)
	}
	vistas := make([][]geo.Punto, len(rutas))
	for i, ru := range rutas {
		vistas[i] = muestrear(ru.Trazado)
	}
	for _, c := range todas {
		if len(rutas) >= MaxAlternativas {
			break
		}
		if c.DistanciaKm > masCorta*maxRazonDesvio {
			continue
		}
		m := muestrear(c.Trazado)
		if len(m) < 2 || daVueltas(m, vistas[0]) {
			continue
		}
		repetida := false
		for _, v := range vistas {
			if parecidas(m, v) || parecidas(v, m) {
				repetida = true
				break
			}
		}
		if repetida {
			continue
		}
		c.Pasos = sinParadas(c.Pasos)
		rutas = append(rutas, c)
		vistas = append(vistas, m)
	}
	return rutas
}

// puntosDeDesvio: ocho puntos a los costados de la línea origen-destino (ver
// `desvios`), con topes en metros. En Las Condes y Providencia los desvíos a más
// de 1–2 km obligan a rodeos largos por las calles de un sentido, así que se
// prueban sobre todo puntos cercanos.
func puntosDeDesvio(a, b geo.Punto) []geo.Punto {
	cos0 := math.Cos(a.Lat * math.Pi / 180)
	dx := (b.Lon - a.Lon) * 111320 * cos0
	dy := (b.Lat - a.Lat) * 110540
	largo := math.Hypot(dx, dy)
	if largo < minLargoDesvioM {
		return nil
	}
	nx, ny := -dy/largo, dx/largo // unitario perpendicular
	var vias []geo.Punto
	for _, d := range desvios {
		tope := maxDesvioCercaM
		if d.costado >= desvioLejos {
			tope = maxDesvioLejosM
		}
		costado := math.Max(minDesvioM, math.Min(tope, largo*d.costado))
		for _, lado := range []float64{1, -1} {
			x := dx*d.avance + nx*costado*lado
			y := dy*d.avance + ny*costado*lado
			vias = append(vias, geo.Punto{Lat: a.Lat + y/110540, Lon: a.Lon + x/(111320*cos0)})
		}
	}
	return vias
}

// muestrear: puntos cada muestraM metros a lo largo del trazado.
func muestrear(trazado [][2]float64) []geo.Punto {
	if len(trazado) < 2 {
		return geo.DesdeLatLon(trazado)
	}
	pl := geo.NuevaPolilinea(geo.DesdeLatLon(trazado))
	largo := pl.Largo()
	var pts []geo.Punto
	for s := 0.0; s < largo; s += muestraM {
		pts = append(pts, pl.PuntoEn(s))
	}
	return append(pts, pl.PuntoEn(largo))
}

// daVueltas: en la parte que se separa de la ruta `base`, el desvío vuelve a
// pasar cerca de un punto por el que ya pasó (al menos 200 m de recorrido
// después). Pasa con los desvíos que llegan al punto de paso y se devuelven, o
// que dan la vuelta a la manzana para retomar la calle. Las vueltas que también
// hace la ruta base (por ejemplo, para salir de un origen en una calle de un
// sentido) no cuentan.
func daVueltas(m, base []geo.Punto) bool {
	const separacion = 8 // muestras: 200 m
	propio := make([]bool, len(m))
	for i, p := range m {
		propio[i] = !cercaDe(p, base)
	}
	for i := range m {
		if !propio[i] {
			continue
		}
		for j := i + separacion; j < len(m); j++ {
			if propio[j] && geo.Distancia(m[i], m[j]) < cruceM {
				return true
			}
		}
	}
	return false
}

// cercaDe: el punto está a menos de cercaM de alguna muestra.
func cercaDe(p geo.Punto, muestras []geo.Punto) bool {
	for _, q := range muestras {
		if geo.Distancia(p, q) < cercaM {
			return true
		}
	}
	return false
}

// parecidas: al menos similitudMax de las muestras de a están cerca de b.
func parecidas(a, b []geo.Punto) bool {
	if len(a) == 0 {
		return true
	}
	cerca := 0
	for _, p := range a {
		if cercaDe(p, b) {
			cerca++
		}
	}
	return float64(cerca)/float64(len(a)) >= similitudMax
}

// sinParadas quita la llegada al punto de paso: para el usuario el desvío es un
// viaje directo de A a B.
func sinParadas(pasos []dominio.Paso) []dominio.Paso {
	out := pasos[:0:0]
	for _, p := range pasos {
		if p.Tipo != "parada" {
			out = append(out, p)
		}
	}
	return out
}
