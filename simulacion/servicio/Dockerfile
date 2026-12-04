# Servicio de simulación (entorno de pruebas). Se construye desde la raíz del
# repositorio porque importa el arnés y la red de simulacion/experimentos/:
#   docker build -f simulacion/servicio/Dockerfile .
FROM python:3.12-slim
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
WORKDIR /app

# Bibliotecas de sistema que enlazan los binarios de SUMO y libsumo (aunque no se use la interfaz gráfica).
RUN apt-get update && apt-get install -y --no-install-recommends \
        libx11-6 libxext6 libxrender1 libgl1 libexpat1 libatomic1 \
    && rm -rf /var/lib/apt/lists/*

COPY simulacion/servicio/requirements.txt simulacion/servicio/requirements.txt
RUN pip install --no-cache-dir -r simulacion/servicio/requirements.txt

# Solo lo que la simulación necesita de la tesis: el arnés, la red del área (Las Condes +
# Providencia, escenario por defecto) con su demanda y planes Webster, y la red del eje.
# Las rutas de valle y punta tarde del área están en git (escala 0,18, speedFactor 0,7).
COPY simulacion/experimentos/src simulacion/experimentos/src
COPY simulacion/experimentos/scenarios/las_condes_providencia/net.net.xml \
     simulacion/experimentos/scenarios/las_condes_providencia/webster_plan_eod_valle.json \
     simulacion/experimentos/scenarios/las_condes_providencia/webster_plan_eod_punta_tarde.json \
     simulacion/experimentos/scenarios/las_condes_providencia/
COPY simulacion/experimentos/scenarios/las_condes_providencia/demand/routes_eod_valle.rou.xml \
     simulacion/experimentos/scenarios/las_condes_providencia/demand/routes_eod_punta_tarde.rou.xml \
     simulacion/experimentos/scenarios/las_condes_providencia/demand/
COPY simulacion/experimentos/scenarios/eje_comunal/net.net.xml \
     simulacion/experimentos/scenarios/eje_comunal/routes.rou.xml \
     simulacion/experimentos/scenarios/eje_comunal/webster_plan.json \
     simulacion/experimentos/scenarios/eje_comunal/
COPY simulacion/servicio simulacion/servicio

ENV TSC_RAIZ=/app/simulacion/experimentos
WORKDIR /app/simulacion/servicio
EXPOSE 8000
CMD ["python", "run.py", "--host", "0.0.0.0"]
