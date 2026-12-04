"""Entorno de aprendizaje por refuerzo multi-agente.

Se construye sobre `sumo-rl`, que ya expone la simulación como entorno
PettingZoo (un agente por intersección). Aquí se fija la especificación del
Dec-POMDP de la tesis —observación, acción, recompensa, restricciones duras—
en un solo lugar, para que entrenamiento y evaluación no puedan divergir.

Decisiones de diseño que conviene poder defender:

* **Verde mínimo y máximo son restricciones del entorno, no penalizaciones
  aprendidas.** Un semáforo que aprende a saltarse el verde mínimo no es
  desplegable, por bueno que sea su retorno. sumo-rl solo aplica el mínimo;
  el máximo lo hace cumplir `SubsetSumoEnvironment._apply_actions`.
* **La recompensa por defecto es la variación de la espera acumulada.** Es la
  de sumo-rl y la más usada, lo que hace comparables los resultados con la
  literatura. Las variantes (presión, penalización por conmutación) se
  seleccionan por nombre para poder correr el ablation.
"""
from __future__ import annotations

import os
import sys

if "SUMO_HOME" not in os.environ:
    import sumo
    os.environ["SUMO_HOME"] = os.path.dirname(sumo.__file__)
sys.path.append(os.path.join(os.environ["SUMO_HOME"], "tools"))

import json  # noqa: E402
import random  # noqa: E402

from gymnasium.utils import EzPickle  # noqa: E402
from pettingzoo import ParallelEnv  # noqa: E402
from pettingzoo.utils import agent_selector, wrappers  # noqa: E402
from pettingzoo.utils.conversions import parallel_wrapper_fn  # noqa: E402
from sumo_rl.environment.env import SumoEnvironment, SumoEnvironmentPZ  # noqa: E402

from tsc.observations import PhaseObservation, WazeCongestionObservation  # noqa: E402


# --------------------------------------------------------------------------
# Control de un subconjunto de semáforos
#
# sumo-rl controla TODOS los semáforos de la red. En el eje comunal solo deben
# aprender los del eje (docs/historico/decisiones/07, decisión 2); los de las transversales siguen
# su programa de tiempo fijo como demanda de contexto. Estas dos subclases
# filtran la lista sin modificar la librería instalada.
# --------------------------------------------------------------------------

class SubsetSumoEnvironment(SumoEnvironment):
    """SumoEnvironment con tres agregados que la tesis necesita y sumo-rl no trae.

    * `controlled_ts`: solo esos semáforos son agentes.
    * `route_pool`: cada episodio usa otra demanda y otra semilla de SUMO. Sin
      esto todos los episodios son la misma hora repetida y la política
      memoriza esos viajes en vez de aprender a controlar.
    * Verde máximo: sumo-rl guarda `max_green` pero no lo aplica en ningún lado;
      aquí se fuerza el cambio (ver `_apply_actions`).
    """

    def __init__(self, *args, controlled_ts=None, route_pool=None, **kwargs):
        super().__init__(*args, **kwargs)
        self._base_seed = self.sumo_seed if isinstance(self.sumo_seed, int) else 0
        self._route_pool = list(route_pool or [])
        random.Random(self._base_seed).shuffle(self._route_pool)
        if controlled_ts:
            pedidos = set(controlled_ts)
            faltan = pedidos - set(self.ts_ids)
            if faltan:
                raise ValueError(f"semáforos que no existen en la red: {sorted(faltan)[:5]}")
            # reset() reconstruye traffic_signals a partir de self.ts_ids
            self.ts_ids = [t for t in self.ts_ids if t in pedidos]
            self.traffic_signals = {t: self.traffic_signals[t] for t in self.ts_ids}
            self.observations = {t: None for t in self.ts_ids}
            self.rewards = {t: None for t in self.ts_ids}

    def reset(self, seed=None, **kwargs):
        if self._route_pool:
            self._route = self._route_pool[self.episode % len(self._route_pool)]
            self.sumo_seed = self._base_seed + self.episode
            seed = None  # el reseteo automático no debe devolver la semilla fija
        return super().reset(seed=seed, **kwargs)

    def _apply_actions(self, actions):
        """Aplica las acciones haciendo cumplir el verde máximo.

        `time_since_last_phase_change` parte al iniciar el ámbar. Se fuerza la
        fase siguiente en la última decisión que aún respeta el máximo, porque
        la próxima llegaría `delta_time` segundos tarde.
        """
        for ts_id, action in actions.items():
            ts = self.traffic_signals[ts_id]
            if not ts.time_to_act:
                continue
            accion = int(action)
            verde = ts.time_since_last_phase_change - ts.yellow_time
            if (accion == ts.green_phase and ts.num_green_phases > 1
                    and verde + self.delta_time > ts.max_green):
                accion = (ts.green_phase + 1) % ts.num_green_phases
            ts.set_next_phase(accion)


class SubsetSumoEnvironmentPZ(SumoEnvironmentPZ):
    """Versión PettingZoo: mismo cuerpo que la de sumo-rl, con el entorno filtrado."""

    def __init__(self, **kwargs):
        EzPickle.__init__(self, **kwargs)
        controlled = kwargs.pop("controlled_ts", None)
        pool = kwargs.pop("route_pool", None)
        self._kwargs = kwargs
        self.seed()
        self.env = SubsetSumoEnvironment(controlled_ts=controlled, route_pool=pool, **kwargs)
        self.agents = self.env.ts_ids
        self.possible_agents = self.env.ts_ids
        self._agent_selector = agent_selector(self.agents)
        self.agent_selection = self._agent_selector.reset()
        self.action_spaces = {a: self.env.action_spaces(a) for a in self.agents}
        self.observation_spaces = {a: self.env.observation_spaces(a) for a in self.agents}
        self.rewards = {a: 0 for a in self.agents}
        self.terminations = {a: False for a in self.agents}
        self.truncations = {a: False for a in self.agents}
        self.infos = {a: {} for a in self.agents}


def _subset_aec_env(**kwargs):
    env = SubsetSumoEnvironmentPZ(**kwargs)
    env = wrappers.AssertOutOfBoundsWrapper(env)
    return wrappers.OrderEnforcingWrapper(env)


subset_parallel_env = parallel_wrapper_fn(_subset_aec_env)


class SubsetSumoParallelEnv(ParallelEnv, EzPickle):
    """Entorno PettingZoo paralelo nativo sobre `SubsetSumoEnvironment`.

    sumo-rl solo trae la versión AEC (un agente a la vez) y `parallel_wrapper_fn` la convierte a
    paralela. Con cientos de agentes esa conversión domina el tiempo: cada paso recorre todos los
    agentes y cada acceso pasa por varias capas de `__getattr__` (perfil del 23-nov con 487
    semáforos: 132 de 224 s en esos accesos, 35 s en SUMO). Esta clase hace lo mismo que la
    cadena AEC → paralela, sin la cadena:

    * aplica todas las acciones (la AEC las aplica una a una con el mismo `_apply_actions`),
    * avanza `delta_time` y calcula observaciones y recompensas una vez,
    * entrega las recompensas del paso, todo truncado al llegar a `num_seconds`, y vacía
      `agents` al terminar, como el envoltorio.

    `TSC_ENV_AEC=1` vuelve a la cadena original (para comparar: ver verificar_entorno_paralelo.py).
    """

    metadata = {"render_modes": [], "name": "subset_sumo_parallel_v0"}

    def __init__(self, controlled_ts=None, route_pool=None, **kwargs):
        # SuperSuit copia el entorno con cloudpickle; como en SumoEnvironmentPZ, se serializan
        # los argumentos del constructor y no la conexión con SUMO
        EzPickle.__init__(self, controlled_ts=controlled_ts, route_pool=route_pool, **kwargs)
        self.env = SubsetSumoEnvironment(controlled_ts=controlled_ts, route_pool=route_pool, **kwargs)
        self.render_mode = None
        self.possible_agents = list(self.env.ts_ids)
        self.agents = []
        self._obs_spaces = {a: self.env.observation_spaces(a) for a in self.possible_agents}
        self._act_spaces = {a: self.env.action_spaces(a) for a in self.possible_agents}

    def observation_space(self, agent):
        return self._obs_spaces[agent]

    def action_space(self, agent):
        return self._act_spaces[agent]

    def _infos(self) -> dict:
        info = self.env._compute_info()
        return {a: dict(info) for a in self.agents}

    def reset(self, seed=None, options=None):
        self.env.reset(seed=seed, options=options)
        self.agents = self.possible_agents[:]
        obs = {a: self.env.observations[a].copy() for a in self.agents}
        return obs, self._infos()

    def step(self, actions):
        env = self.env
        if env.fixed_ts:
            for _ in range(env.delta_time):
                env._sumo_step()
        else:
            env._apply_actions({a: actions[a] for a in self.agents if a in actions})
            env._run_steps()
        env._compute_observations()
        recompensas = env._compute_rewards()
        fin = env._compute_dones()["__all__"]
        obs = {a: env.observations[a].copy() for a in self.agents}
        rewards = {a: recompensas[a] for a in self.agents}
        terminations = {a: False for a in self.agents}
        truncations = {a: fin for a in self.agents}
        infos = self._infos()
        if fin:
            self.agents = []
        return obs, rewards, terminations, truncations, infos

    def render(self):
        return None

    def close(self):
        self.env.close()


def controlled_tls(scenario: str, control: str = "auto") -> list | None:
    """Lista de semáforos que controla el agente.

    control = "todos" → None (todos los de la red, comportamiento de sumo-rl)
    control = "eje"   → la lista `eje` de <escenario>/tls_eje.json (scripts/red/list_axis_tls.py)
    control = "auto"  → "eje" si existe tls_eje.json, si no "todos"
    control = otro    → la lista `eje` de <escenario>/tls_<control>.json (p. ej. "providencia",
                        scripts/red/listar_tls_comuna.py)
    """
    if control not in ("auto", "eje", "todos"):
        ruta = os.path.join(scenario, f"tls_{control}.json")
        with open(ruta, encoding="utf-8") as f:
            return json.load(f)["eje"]
    path = os.path.join(scenario, "tls_eje.json")
    if control == "todos" or (control == "auto" and not os.path.exists(path)):
        return None
    if not os.path.exists(path):
        raise FileNotFoundError(f"falta {path}: corre scripts/red/list_axis_tls.py")
    with open(path, encoding="utf-8") as f:
        return json.load(f)["eje"]


def pressure_reward(ts) -> float:
    """Recompensa basada en la presión de la intersección (estilo PressLight)."""
    return -abs(ts.get_pressure())


def queue_reward(ts) -> float:
    return -float(sum(ts.get_lanes_queue()))


def null_reward(ts) -> float:
    """Para evaluar: la política no usa la recompensa y calcularla (espera por vehículo) cuesta."""
    return 0.0


REWARDS = {
    "wait": "diff-waiting-time",   # por defecto en sumo-rl
    "queue": queue_reward,
    "pressure": pressure_reward,
    "speed": "average-speed",
    "nula": null_reward,
}


def _global_phase_observation():
    from tsc.mappo import GlobalPhaseObservation
    return GlobalPhaseObservation


OBSERVACIONES = {
    "estandar": None,          # la de sumo-rl: una columna por pista
    "fase": PhaseObservation,  # una columna por fase, igual en todo cruce
    "fase_global": "global",   # fase + bloque global para el crítico de MAPPO (tsc.mappo)
}


def accion_real(accion: int, n_fases: int) -> int:
    """Traduce la salida de la red a la fase del semáforo.

    La red tiene tantas salidas como el cruce con más fases. En el entrenamiento,
    `pad_action_space_v0` de SuperSuit convierte las salidas sobrantes en la
    fase 0; la evaluación debe hacer lo mismo o estaría ejecutando otra política.
    """
    return int(accion) if int(accion) < n_fases else 0


def make_parallel_env(
    net_file: str,
    route_file: str,
    *,
    reward: str = "wait",
    num_seconds: int = 3600,
    delta_time: int = 5,
    yellow_time: int = 3,
    min_green: int = 10,
    max_green: int = 60,
    seed: int = 0,
    out_csv: str | None = None,
    gui: bool = False,
    use_waze_obs: bool = False,
    tls_ids: list | None = None,
    obs: str = "estandar",
    route_pool: list | None = None,
):
    """Entorno PettingZoo paralelo: un agente por intersección.

    `tls_ids` limita los agentes a esos semáforos; los demás conservan su
    programa de tiempo fijo. None = todos (comportamiento original).
    `obs` elige la observación ("estandar" de sumo-rl o "fase", ver
    `tsc.observations.PhaseObservation`). `route_pool` rota la demanda por
    episodio.
    """
    if reward not in REWARDS:
        raise ValueError(f"reward debe ser uno de {sorted(REWARDS)}")
    if obs not in OBSERVACIONES:
        raise ValueError(f"obs debe ser una de {sorted(OBSERVACIONES)}")

    env_kwargs = {
        "net_file": net_file,
        "route_file": route_file,
        "out_csv_name": out_csv,
        "use_gui": gui,
        "num_seconds": num_seconds,
        "delta_time": delta_time,
        "yellow_time": yellow_time,
        "min_green": min_green,
        "max_green": max_green,
        "reward_fn": REWARDS[reward],
        "sumo_seed": seed,
        "sumo_warnings": False,
        # Métricas por paso: nadie las lee aquí (la evaluación usa tripinfo) y
        # recorrer vehículo por vehículo en cada decisión domina el tiempo.
        "add_system_info": False,
        "add_per_agent_info": False,
    }

    if OBSERVACIONES[obs] == "global":
        env_kwargs["observation_class"] = _global_phase_observation()
    elif OBSERVACIONES[obs] is not None:
        env_kwargs["observation_class"] = OBSERVACIONES[obs]
    if use_waze_obs:
        env_kwargs["observation_class"] = WazeCongestionObservation

    if os.environ.get("TSC_ENV_AEC") == "1":  # cadena AEC original de sumo-rl, solo para comparar
        return subset_parallel_env(controlled_ts=list(tls_ids) if tls_ids else None,
                                   route_pool=route_pool, **env_kwargs)
    return SubsetSumoParallelEnv(controlled_ts=list(tls_ids) if tls_ids else None,
                                 route_pool=route_pool, **env_kwargs)


def make_sb3_vec_env(num_vec_envs: int = 1, num_cpus: int = 1, **kwargs):
    """Adapta el entorno PettingZoo a un VecEnv de Stable-Baselines3.

    Se usa *parameter sharing*: una sola red que actúa en todas las
    intersecciones, tratando a cada agente como una muestra más del lote.
    Es la variante IPPO más barata de entrenar y el punto de partida natural
    antes de pasar a un crítico centralizado (MAPPO).
    """
    import supersuit as ss
    from stable_baselines3.common.vec_env import VecMonitor

    env = make_parallel_env(**kwargs)
    # sumo-rl no define `render_mode` en su envoltorio PettingZoo y SuperSuit
    # lo exige. Se fija aquí en lugar de parchear la dependencia.
    if not hasattr(env.unwrapped, "render_mode"):
        env.unwrapped.render_mode = None
    env = ss.pad_observations_v0(env)      # intersecciones con distinto nº de fases
    env = ss.pad_action_space_v0(env)
    env = ss.pettingzoo_env_to_vec_env_v1(env)
    env = ss.concat_vec_envs_v1(
        env, num_vec_envs, num_cpus=num_cpus, base_class="stable_baselines3"
    )
    return VecMonitor(env)
