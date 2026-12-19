# SPEC-001 — Arquitectura Base y Prototipo *Greybox*

- **ID:** `SPEC-001`
- **Título:** Arquitectura Base y Prototipo *Greybox*
- **Estado:** `Implementada y Verificada en Godot 4.8 Headless (Lista para prueba interactiva)`
- **Metodología:** Spec-Driven Development (SDD) — *Specify → Plan → Tasks → Implement → Verify* (`Context.md`)
- **Dependencias:** [SPEC-000-apk-audit.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/specs/SPEC-000-apk-audit.md) (`Cerrada`), [GDD_Reference.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/reference/GDD_Reference.md), [ADR-001-arcade-vehicle-and-corner-system.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/adr/ADR-001-arcade-vehicle-and-corner-system.md)

---

## Parte A — SPECIFY

### 1. Objetivo
Construir la arquitectura base en **Godot Engine 4.x** y un prototipo funcional *greybox* (con primitivas geométricas) que valide:
- La configuración *data-driven* en `src/data/` con los parámetros reales extraídos en `SPEC-000`.
- La abstracción de controles (`InputManager`: inclinación/acelerómetro calibrable, botones táctiles, teclado y gesto *Swipe* horizontal para **giros de 90° en intersecciones**).
- Las físicas arcade del vehículo (`CarController` sobre `CharacterBody3D`), la cámara trasera dinámica (`CarCamera`) y el generador infinito de autopista por tramos cardinales (rectas, intersecciones `CornerL`/`CornerR`/`CornerT` y biomas `City`/`Desert`) con **Object Pooling estricto (*Zero GC Spikes*)**.

### 2. Alcance

#### Incluido en `SPEC-001`
- Configuración base del proyecto Godot `4.8.stable` (`mobile` Vulkan, `Jolt Physics`) en `src/mutant-roadkill-remaster/project.godot` (orientación horizontal, capas de colisión, acciones de input y 4 Autoloads).
- Autoloads centrales: `EventBus`, `DataManager`, `InputManager` y `PoolManager` (+ clase base `PoolableNode3D`).
- Tablas de datos JSON en `src/data/`: `vehicles.json` (8 vehículos de `GDD_Reference.md`), `track_config.json` (secuencia `level_01`, biomas, intervalos de giro, niebla) y `controls_config.json` (parámetros de tilt, swipe, conducción y cámara).
- Vehículo *greybox* (`CarController` + `VisualRoot` + 4 ruedas + 4 nodos marcadores `MonsterSlotLF/LB/RF/RB`) y `CarCamera`.
- Generador infinito `TrackGenerator` y 7 chunks *greybox* reciclables (`straight_city`, `straight_desert`, `transition_city_desert`, `transition_desert_city`, `corner_left`, `corner_right`, `corner_t`) con *Floating Origin* cada `500.0 m`.
- Escena `src/gameplay/greybox_main.tscn` y `DebugHUD` mínimo (FPS, distancia, velocidad, bioma, vehículo activo, estado de esquina, alertas `SWIPE LEFT / RIGHT`, botón de calibración, contador `PoolManager.runtime_allocations` y reinicio rápido).

#### Excluido explícitamente (reservado a specs futuras)
- Mutantes, obstáculos en calzada, daño a la armadura y raspado de mutantes (`SPEC-002`).
- Nitro, Shock, Súper Bomba, armas (`InCarWeapon` / `OnCarWeapon`), medidor de energía/ruleta y audio reactivo (`SPEC-003`).
- Economía offline, garaje completo, guardado JSON de perfil y UI responsiva final (`SPEC-004`).
- Arte 3D remasterizado, shaders finales y exportación `arm64-v8a` (`SPEC-005`).

---

### 3. Requisitos Funcionales

- **RF-01 — Configuración del Proyecto Godot 4.8 (`src/mutant-roadkill-remaster/project.godot`):**
  - Orientación `sensor_landscape` (`window/handheld/orientation = 4`), renderizador `mobile` (Vulkan) y físicas `Jolt Physics`.
  - Capas de colisión 3D nombradas del 1 al 7 (`Road`, `Player`, `GuardrailWall`, `Obstacles`, `Mutants`, `Pickups`, `CornerTrigger`).
  - Registro de los 4 Autoloads en orden de dependencia: `EventBus`, `DataManager`, `InputManager`, `PoolManager`.

- **RF-02 — Persistencia de Balance *Data-Driven* (`src/data/` + `DataManager`):**
  - `DataManager` carga y valida al arrancar `vehicles.json`, `track_config.json` y `controls_config.json`.
  - Prohibido hardcodear en GDScript velocidades, dimensiones, umbrales de esquina, intervalos de bioma, sensibilidad o parámetros de cámara.

- **RF-03 — `InputManager` (Dirección Continua + *Swipe* 90°):**
  - Soporta 3 modos de dirección lateral intercambiables en caliente (`TILT`, `TOUCH_BUTTONS`, `KEYBOARD`), exponiendo `steer_value: float` normalizado en `[-1.0, 1.0]`.
  - Modo `TILT`: lee `Input.get_gravity()` (con fallback a `Input.get_accelerometer()`), resta un offset de calibración neutra (`calibrate_tilt()`), aplica zona muerta (`deadzone`), curva de sensibilidad y filtro EMA (*low-pass*).
  - Modo `KEYBOARD`: `A`/`D` o `ui_left`/`ui_right` suavizados; `Q`/`E` disparan giro izquierdo/derecho para pruebas rápidas en PC.
  - Modo `TOUCH_BUTTONS`: acepta entradas de botones virtuales izquierda/derecha desde HUD.
  - Detección de *Swipe* horizontal: soporta `InputEventScreenTouch`/`InputEventScreenDrag` en móvil y arrastre de botón primario del mouse en escritorio; al superar `min_swipe_distance_ratio` (o `min_swipe_px`) dentro de `max_swipe_duration_sec` con predominio horizontal, emite `swipe_turn_requested(direction: int)` (`-1` izquierda, `+1` derecha).

- **RF-04 — Vehículo Arcade (`CarController` sobre `CharacterBody3D`):**
  - Avance longitudinal automático siguiendo la tabla `_speedGrades` del vehículo activo en `vehicles.json` (`40→70 m/s`), emitiendo `EventBus.speed_grade_changed` al cambiar de escalón.
  - Movimiento lateral fluido dentro de la calzada (`±12.0 m`) parametrizado por `steer_max` y `angle_diff_curve_t`.
  - Detección de raspado de guardarraíl: al superar `|lateral_offset| >= 11.0 m` (`k_death_block_x`), limita el desplazamiento y emite `EventBus.guardrail_scraped(side: int)` (gancho preparado para expulsión de mutantes en `SPEC-002`).
  - Rig visual en `VisualRoot`: giro de ruedas delanteras, rotación por velocidad de las 4 ruedas, *roll* lateral (`±10°`), *yaw* (`±60°`), *pitch* (`±15°`), y propiedad expuesta `mutant_tip_roll_deg: float` (clamped a `±75°`) lista para `SPEC-002`.
  - 4 nodos marcadores hijos en `VisualRoot`: `MonsterSlotLF`, `MonsterSlotLB`, `MonsterSlotRF`, `MonsterSlotRB`.

- **RF-05 — Sistema de Giro de 90° en Intersecciones (*Swipe to Turn*):**
  - Máquina de estados `CarCorneringState`: `NORMAL`, `IN_LIVE_CORNER_ZONE`, `IN_DEAD_CORNER_ZONE`, `AUTO_CORNERING`.
  - Al aproximarse a un `CornerTrigger` (`CornerL`, `CornerR` o `CornerT`):
    - A `65.0 m` (`k_corner_alert_distance`): emite `EventBus.corner_approached(corner_type, distance)` para mostrar aviso visual `SWIPE LEFT` / `SWIPE RIGHT`.
    - Entre `50.0 m` (`k_corner_start_distance`) y `10.0 m` (`k_corner_dead_distance`): entra en `IN_LIVE_CORNER_ZONE`. Un *swipe* cuya dirección coincida con una salida válida de la intersección inicia `AUTO_CORNERING`.
    - Si el *swipe* ocurre dentro de `[20.0 m, 40.0 m]` (`_prefectRangeMin/Max`), emite `EventBus.perfect_action_triggered(&"drift")`.
    - Durante `AUTO_CORNERING`: el vehículo describe un arco circular suave de 90° con radio `k_corner_radius = 30.0 m` hasta alinearse exactamente al nuevo eje cardinal y transiciona a `NORMAL`.
    - Si el vehículo cruza `10.0 m` (`IN_DEAD_CORNER_ZONE`) sin haber ejecutado un giro válido, choca contra la barrera frontal, detiene la marcha y emite `EventBus.player_crashed(&"ByCorner")`.

- **RF-06 — Cámara Trasera Dinámica (`CarCamera`):**
  - Modos `NORMAL` y `CORNERING_FOLLOW`.
  - En `NORMAL`: sigue al vehículo con offset configurado, *tracking* lateral amortiguado y FOV dinámico interpolado según velocidad actual.
  - En `CORNERING_FOLLOW`: suaviza la rotación orbital durante el giro de 90° para mantener visibilidad de la salida sin saltos bruscos, retornando progresivamente a `NORMAL`.
  - Expone `add_trauma(amount: float)` para *screen shake* (`k_shake_time = 0.5 s` máximo) usable en choques y futuros power-ups.

- **RF-07 — Generador Infinito con *Object Pooling* (`PoolManager` + `TrackGenerator`):**
  - `PoolManager` pre-instancia al iniciar todas las escenas de chunks definidas en `track_config.json` y expone los contadores `active_count`, `pooled_count` y `runtime_allocations`.
  - `TrackGenerator` sigue fielmente la secuencia de `level_01`:
    1. `City` inicial (`level_00_track_01` → `02` → `level_01_track_01`),
    2. `Transition City→Desert` + `Desert` (`level_02_track_01`, 2 loops sin esquinas 90°),
    3. `Transition Desert→City` + `City` (`level_01_track_02`),
    4. Segundo bloque `Desert` (2 loops),
    5. `Endless City` (`level_01_track_02_endless`, bucle infinito con giros cada 3 chunks).
  - Ventana activa: **6 chunks adelante** (~480 m, superior al `fog_end_distance = 350 m`) y **1 chunk atrás** (~80 m).
  - En `CornerT`: pre-genera **2 chunks rectos en cada rama** (izquierda y derecha) al entrar en ventana; tras elegir rama por *swipe*, continúa la generación por la rama elegida y devuelve los chunks de la rama descartada al pool cuando quedan atrás.
  - *Floating Origin*: si `player.global_position.length() >= 500.0 m` en XZ y `cornering_state == NORMAL`, traslada al vehículo y todos los hijos de `WorldRoot` por `-offset_xz`.

- **RF-08 — Escena *Greybox* y Overlay de Depuración (`greybox_main` + `DebugHUD`):**
  - Iluminación direccional, entorno con niebla lineal (`200.0 m – 350.0 m`, color `RGB(0.5608, 0.5961, 0.6706)`).
  - Overlay `DebugHUD` (respetando *safe areas*) con: FPS, distancia (`m` y `mi`), velocidad actual y grado, bioma actual, vehículo activo, `CarCorneringState`, alerta direccional `SWIPE LEFT / RIGHT` + badge `PERFECT DRIFT`, contadores de `PoolManager`, selector de vehículo (`V`), selector de modo de input (`M`), calibración de tilt (`C`) y reinicio rápido (`R`).

---

### 4. Requisitos No Funcionales

- **RNF-01 (*Zero GC Spikes*):** `PoolManager.runtime_allocations == 0` durante toda la carrera tras la precarga inicial.
- **RNF-02 (Tipado estático estricto):** Todo script GDScript usa `class_name` (cuando corresponda) y tipado explícito en variables, parámetros y retornos; sin errores ni warnings de tipado.
- **RNF-03 (Bajo acoplamiento):** Toda comunicación transversal pasa por `EventBus` o interfaces explícitas.
- **RNF-04 (Rendimiento móvil):** ≥ 60 FPS constantes en escritorio y diseño preparado para 60/120 FPS en Android `arm64-v8a`.
- **RNF-05 (Precisión numérica a larga distancia):** Distancia total almacenada en `float` (64-bit) y *Floating Origin* cada `500.0 m` para evitar vibración de vértices más allá de `20,000 m`.

---

### 5. Casos Borde

| ID | Escenario | Comportamiento Esperado |
|---|---|---|
| `CB-01` | *Swipe* en dirección inválida para `CornerL` o `CornerR` (ej. swipe derecha en curva izquierda) | El *swipe* se ignora; el coche sigue en `IN_LIVE_CORNER_ZONE` permitiendo corregir si aún está antes de `10 m`. |
| `CB-02` | *Swipe* en tramo recto (`NORMAL`, sin esquina en ventana activa) | Se ignora completamente sin desviar el vehículo. |
| `CB-03` | Múltiples *swipes* rápidos durante `AUTO_CORNERING` | Bloqueados/ignorados hasta que finalice el giro de 90° y vuelva a `NORMAL`. |
| `CB-04` | El jugador no gira antes de entrar en `IN_DEAD_CORNER_ZONE` (`< 10 m`) | Impacto frontal contra barrera, emisión de `player_crashed(&"ByCorner")`, detención y opción de reinicio rápido (`R` o botón). |
| `CB-05` | Elección de rama izquierda o derecha en `CornerT` | Solo continúa la rama elegida; la rama descartada se recicla íntegra en `PoolManager` sin fugas. |
| `CB-06` | Umbral de *Floating Origin* (`500 m`) alcanzado en medio de `AUTO_CORNERING` | El *shift* de origen se pospone hasta volver a `NORMAL` para mantener estable el pivote del arco. |
| `CB-07` | Entorno sin acelerómetro/giroscopio (PC) | `InputManager` maneja sensores nulos sin excepciones y permite probar con teclado, arrastre de mouse y botones táctiles simulados. |
| `CB-08` | Reinicio de carrera (`R`) en cualquier estado (en marcha o tras choque) | Todos los chunks activos regresan al pool, se restablece distancia `0.0 m`, eje cardinal `0°`, vehículo y cámara, con `runtime_allocations == 0`. |

---

### 6. Criterios de Aceptación Verificables

- **CA-01:** `src/project.godot` abre y ejecuta `greybox_main.tscn` en Godot 4.x sin errores ni warnings.
- **CA-02:** `DataManager` carga los 8 vehículos de `vehicles.json`; pulsar `V` cambia dimensiones físicas/visuales, velocidad base, `steer_max` y tabla de `_speedGrades`.
- **CA-03:** Conducción lateral funcional mediante `KEYBOARD` (`A`/`D`), `TOUCH_BUTTONS` (en pantalla) y `TILT` (calibrable con `C`); *swipe* funcional con `Q`/`E`, arrastre de mouse y gesto táctil.
- **CA-04:** En bioma `City` aparecen esquinas `L`, `R` y `T`; la alerta aparece a `65 m`, el giro responde en `[50, 10] m`, el rango `[40, 20] m` dispara `PERFECT DRIFT` y omitir el giro dispara `ByCorner`.
- **CA-05:** Se observa la transición de biomas `City → Desert → City` siguiendo `track_config.json`, sin intersecciones 90° dentro de `Desert`.
- **CA-06:** Tras conducir > 2,000 m (incluyendo ≥ 3 giros 90° y ≥ 2 shifts de *Floating Origin*), `PoolManager.runtime_allocations == 0` y los chunks activos permanecen acotados.
- **CA-07:** `CarCamera` ejecuta `CORNERING_FOLLOW` en los 4 ejes cardinales (`0°, 90°, 180°, 270°`) sin inversión de ejes ni saltos bruscos.
- **CA-08:** 5 reinicios consecutivos (`R`) mantienen `runtime_allocations == 0` y cero nodos huérfanos.

---

## Parte B — PLAN

### 1. Estructura de Archivos a Crear en `src/mutant-roadkill-remaster/`

```text
src/mutant-roadkill-remaster/
├── project.godot
├── core/
│   ├── event_bus.gd
│   ├── data_manager.gd
│   ├── input_manager.gd
│   ├── pool_manager.gd
│   └── poolable_node_3d.gd
├── data/
│   ├── vehicles.json
│   ├── track_config.json
│   └── controls_config.json
├── gameplay/
│   ├── greybox_main.gd
│   ├── greybox_main.tscn
│   ├── vehicle/
│   │   ├── car_controller.gd
│   │   ├── car_controller.tscn
│   │   └── car_camera.gd
│   └── track/
│       ├── track_chunk.gd
│       ├── corner_trigger.gd
│       ├── track_generator.gd
│       ├── chunk_straight_city.tscn
│       ├── chunk_straight_desert.tscn
│       ├── chunk_transition_city_desert.tscn
│       ├── chunk_transition_desert_city.tscn
│       ├── chunk_corner_left.tscn
│       ├── chunk_corner_right.tscn
│       └── chunk_corner_t.tscn
└── ui/
    ├── debug_hud.gd
    └── debug_hud.tscn
```

### 2. Matriz de Capas de Colisión (`project.godot`)

| Capa | Nombre | Uso en `SPEC-001` | Uso futuro |
|---:|---|---|---|
| 1 | `Road` | Calzada estática de chunks | Raycasts de suelo / proyectiles |
| 2 | `Player` | `CarController` (`CharacterBody3D`) | Colisiones con mutantes/obstáculos |
| 3 | `GuardrailWall` | Límites laterales y barrera frontal de esquinas | Raspado de mutantes (`SPEC-002`) |
| 4 | `Obstacles` | *(Reservada)* | Autos destruidos / barreras (`SPEC-002`) |
| 5 | `Mutants` | *(Reservada)* | Enemigos (`SPEC-002`) |
| 6 | `Pickups` | *(Reservada)* | Power-ups en vía (`SPEC-003`) |
| 7 | `CornerTrigger` | `Area3D` de intersecciones | — |

### 3. Contrato de Señales (`EventBus`)

```gdscript
signal run_started(vehicle_id: StringName)
signal run_distance_updated(distance_meters: float)
signal biome_changed(biome_id: StringName)
signal corner_approached(allowed_directions: int, distance_meters: float)
signal corner_zone_changed(state: int, allowed_directions: int)
signal corner_turn_executed(direction: int, is_perfect: bool)
signal perfect_action_triggered(action_id: StringName)
signal guardrail_scraped(side: int)
signal player_crashed(reason: StringName)
signal speed_grade_changed(grade_index: int, min_speed: float, max_speed: float)
```

### 4. Esquemas JSON y Parámetros Estimados (Sustitución de `.so` de `SPEC-000`)

#### `src/data/vehicles.json`
Contendrá los 8 vehículos de `GDD_Reference.md` (`car01`, `car02`, `Pickup`, `jeep`, `car03`, `SUV_black`, `car_camaro`, `car_prime`) con:
- `id`, `display_name`, `max_hp`, `mass_kg`, `dimensions` (`width`, `length`, `height`), `base_speed`, `nitro_max_speed`, `steer_max_deg`, `angle_diff_curve_t`, `speed_grades` (`[{distance, min_speed, max_speed}]`), `passive_buff`, `ui_indicators`.

#### `src/data/track_config.json`
- `road_width: 24.0`, `straight_chunk_length: 80.0`, `corner_chunk_size: 100.0`
- `chunks_ahead: 6`, `chunks_behind: 1`, `corner_t_preview_chunks: 2`, `floating_origin_threshold: 500.0`
- `corner_constants`: `radius: 30.0`, `alert_distance: 65.0`, `start_distance: 50.0`, `dead_distance: 10.0`, `perfect_min_distance: 20.0`, `perfect_max_distance: 40.0`
- `fog`: `enabled: true`, `begin: 200.0`, `end: 350.0`, `color: [0.5608, 0.5961, 0.6706, 1.0]`
- `level_sequence`: bloques fieles a `level_01` (`City` [chunks hasta giro 6, luego 3, luego 3–4, `L=0.35 / R=0.35 / T=0.30`] → `Desert` [sin giros, 2 loops] → `City` [1 loop] → `Desert` [2 loops] → `Endless City` [giro c/3 chunks]).
- `pool_prewarm`: `straight_city: 12`, `straight_desert: 12`, `transition_city_desert: 2`, `transition_desert_city: 2`, `corner_left: 3`, `corner_right: 3`, `corner_t: 3`.

#### `src/data/controls_config.json` (Parámetros estimados para reemplazar `libunity.so` / PhysX 2.x)
- **Conducción arcade (`vehicle_handling`):**
  - `lateral_accel: 26.0`, `lateral_damping: 7.5`, `max_lateral_speed: 18.0`
  - `max_offset_x: 12.0`, `scrape_offset_x: 11.0`, `visual_max_roll_deg: 10.0`, `visual_max_yaw_deg: 18.0`, `visual_max_pitch_deg: 5.0`, `wheel_radius: 0.45`
- **Tilt (`tilt`):** `deadzone: 0.06`, `max_angle_rad: 0.45`, `low_pass_alpha: 0.18`, `sensitivity: 1.0`, `invert: false`
- **Swipe (`swipe`):** `min_distance_ratio: 0.05`, `min_distance_px: 56.0`, `max_duration_sec: 0.35`, `horizontal_dominance: 1.4`
- **Cámara (`camera`):** `follow_offset: [0.0, 6.8, 12.0]`, `look_ahead_distance: 24.0`, `look_target_y: 1.2`, `lateral_follow_ratio: 0.45`, `pos_lerp_speed: 10.0`, `rot_lerp_speed: 8.5`, `corner_rot_lerp_speed: 5.5`, `fov_base: 65.0`, `fov_max: 78.0`, `max_shake_time: 0.5`, `max_shake_offset: 0.45`

---

## Parte C — TASKS (Ordenadas por Dependencias)

1. `[x]` **`T-01` — Inicialización del proyecto Godot 4.8 (`src/mutant-roadkill-remaster/project.godot`):** configurar viewport landscape, capas de colisión 1–7, acciones de input de teclado y registro de Autoloads.
2. `[x]` **`T-02` — Archivos JSON y `DataManager`:** crear `vehicles.json`, `track_config.json`, `controls_config.json` y `core/data_manager.gd` con carga y validación tipada.
3. `[x]` **`T-03` — `EventBus` y `PoolManager`:** implementar `core/event_bus.gd`, `core/poolable_node_3d.gd` y `core/pool_manager.gd` con precalentamiento y conteo estricto de `runtime_allocations`.
4. `[x]` **`T-04` — `InputManager`:** implementar `core/input_manager.gd` con modos `TILT`, `TOUCH_BUTTONS`, `KEYBOARD`, calibración de gravedad/acelerómetro y detector de *Swipe* horizontal (táctil + mouse + `Q`/`E`).
5. `[x]` **`T-05` — Chunks *Greybox* y Triggers:** crear `track_chunk.gd`, `corner_trigger.gd` y las 7 escenas `.tscn` *greybox* (`straight_city`, `straight_desert`, `transition_*`, `corner_left`, `corner_right`, `corner_t`).
6. `[x]` **`T-06` — `TrackGenerator` y *Floating Origin*:** implementar secuencia `level_01`, ventana deslizante 6+1, ramas previsualizadas en `CornerT`, reciclaje en `PoolManager` y desplazamiento de origen a `500.0 m`.
7. `[x]` **`T-07` — `CarController` y Máquina `CorneringState`:** implementar avance por `_speedGrades`, conducción lateral `±12 m`, evento de raspado `±11 m`, rig visual + 4 `MonsterSlot*`, y transición completa `NORMAL → IN_LIVE_CORNER_ZONE → AUTO_CORNERING` (arco Bézier) / `IN_DEAD_CORNER_ZONE`.
8. `[x]` **`T-08` — `CarCamera`:** implementar seguimiento `NORMAL`, `CORNERING_FOLLOW`, FOV dinámico y API `add_trauma()`.
9. `[x]` **`T-09` — Escena `greybox_main` y `DebugHUD`:** integrar iluminación, niebla `200–350 m`, UI de diagnóstico, botones táctiles opcionales, alerta `SWIPE LEFT/RIGHT` y reinicio rápido `R`.
10. `[x]` **`T-10` — Verificación Integral (`Verify`):** validar criterios `CA-01` a `CA-08` en Godot 4.8 headless (`tools/verify_spec001.gd`), comprobando `runtime_allocations == 0` tras > 2,600 m y 5 reinicios.

---

## Parte D — VERIFY (Protocolo de Validación)

1. Validación estática de scripts y carga sin errores/warnings en el editor o CLI de Godot 4.x.
2. Prueba funcional en escena *greybox* (`greybox_main.tscn`) cubriendo `CA-01`..`CA-08`:
   - Cambio entre los 8 vehículos (`V`) y verificación de dimensiones/velocidades.
   - Giros de 90° en `CornerL`, `CornerR` y ambas ramas de `CornerT` con registro de `PERFECT DRIFT` en `[20, 40] m` y choque `ByCorner` al omitir el giro.
   - Cruce completo `City → Desert → City` y > 2 shifts de *Floating Origin*.
   - Confirmación en `DebugHUD` de `runtime_allocations == 0` durante toda la sesión y tras 5 reinicios (`R`).
