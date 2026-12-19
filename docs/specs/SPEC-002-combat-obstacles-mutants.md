# SPEC-002 — Sistema de Combate, Obstáculos y Mutantes

- **ID:** `SPEC-002`
- **Título:** Sistema de Combate, Obstáculos y Mutantes
- **Estado:** `Implementada y Verificada en Godot 4.8 Headless (Lista para prueba interactiva)`
- **Metodología:** Spec-Driven Development (SDD) — *Specify → Plan → Tasks → Implement → Verify* (`Context.md`)
- **Dependencias:** [SPEC-000-apk-audit.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/specs/SPEC-000-apk-audit.md) (`Cerrada`), [SPEC-001-base-architecture-greybox.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/specs/SPEC-001-base-architecture-greybox.md) (`Cerrada`), [GDD_Reference.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/reference/GDD_Reference.md), [ADR-001-arcade-vehicle-and-corner-system.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/adr/ADR-001-arcade-vehicle-and-corner-system.md)

---

## Parte A — SPECIFY

### 1. Objetivo
Implementar sobre el prototipo *greybox* de `SPEC-001` el bucle completo de peligro y combate cuerpo a cuerpo/vehicular:
- Obstáculos estáticos en carretera con patrones progresivos por dificultad y diferenciación entre **choque frontal** (daño a la armadura) y **roce lateral** (raspado).
- Las **18 definiciones de mutantes** de `GDD_Reference.md` en sus 3 arquetipos activos (*Jumper*, *Claw/ThickArmor* y *Bomber/Explosion*) con máquina de estados, regeneración `_R` y *Object Pooling* estricto (*Zero GC Spikes*).
- Sistema de 4 slots de adhesión al vehículo (`MonsterSlotLF/LB/RF/RB`), inclinación hasta vuelco (`75°`), **raspado lateral únicamente contra obstáculos** (`Scrape off mutants!`) y **expulsión centrífuga en curvas de 90°** al girar hacia el lado opuesto, sistema de combos (`2.0 s`), monedas de carrera (`SC`) y flujo completo de ***Game Over*** con reinicio limpio.

### 2. Alcance

#### Incluido en `SPEC-002`
- Nuevas tablas *data-driven* en `src/mutant-roadkill-remaster/data/`:
  - `obstacles.json`: 4 arquetipos *greybox* (`obs_wrecked_car`, `obs_wrecked_truck`, `obs_concrete_barrier`, `obs_road_barricade`) y biblioteca de patrones por dificultad (`easy_guide`, `easy`, `normal`, `hard`, `veryhard`) con carril libre garantizado `≥ 5.5 m`.
  - `mutants.json`: las 18 definiciones exactas de `MutantData`, `drag_attack_levels` (`lv1..lv3`), los 13 tiers de `MutantLevelData` (`200 m` → `19,300+ m`), los 5 spawns especiales de `LuckyMutant`, los 3 mutantes iniciales (`start_ground_mutants`) y `ComboData` (`2.0 s`).
- Sistema de armadura del vehículo en `CarController`: `current_hp` / `max_hp` (`2..6` según vehículo), ventana de invulnerabilidad (`0.8 s`), penalización temporal de velocidad tras impacto (`×0.6` recuperada en `3.0 s`), y soporte unificado a las 5 causas de muerte (`ByCorner`, `ByObstacle`, `ByClaw`, `ByExplosion`, `ByJumper`).
- `Obstacle` (`PoolableNode3D`) + `ObstacleSpawner` enlazado a `TrackGenerator` (`chunk_spawned` / `chunk_released`).
- `Mutant` (`PoolableNode3D` único y *data-driven*, prewarm `28`) + `MutantSpawner` + `CombatManager`.
- Mecánica de raspado lateral (`Scrape off mutants!`) **únicamente contra costados de obstáculos** (el guardarraíl no expulsa mutantes), **expulsión centrífuga en giros de 90°** (`slot_side == -direction`), y acciones `PERFECT` (`scratch_mutant` `+1 SC`, `break_attack` `+3 SC`, `miss_explosion` `+3 SC`).
- Flujo de *Game Over* (`GameOverOverlay`) con causa contextual, distancia, kills, combo máximo, SC acumulados y botón `Play Again [R]`.
- Extensión de `DebugHUD`: barra de HP, mutantes colgados por costado, combo/kills/SC y tecla de depuración temporal `[K]` para infligir daño directo a mutantes adheridos (validación de HP/regeneración `_R` antes de `SPEC-003`).

#### Excluido explícitamente (reservado a specs futuras)
- Armas (`InCarWeapon` / `OnCarWeapon`), Nitro, Shock, Súper Bomba, Repair Kit, ruleta de energía y audio reactivo (`SPEC-003`).
- Guardado persistente JSON, garaje de compras, misiones/cofres y pantalla de Revive (`SPEC-004`).
- Modelos 3D finales, animaciones esqueléticas y partículas finales (`SPEC-005`).

---

### 3. Requisitos Funcionales

- **RF-01 — Datos de Combate *Data-Driven* (`obstacles.json` y `mutants.json` + `DataManager`):**
  - `DataManager` carga y valida ambos JSON al arranque. Prohibido hardcodear estadísticas de mutantes, pesos de oleadas, patrones de obstáculos o recompensas en GDScript.

- **RF-02 — Extensión de `EventBus` (retrocompatible con `SPEC-001`):**
  - Nuevas señales tipadas:
    - `chunk_spawned(chunk: TrackChunk)`
    - `chunk_released(chunk: TrackChunk)`
    - `player_hp_changed(current_hp: int, max_hp: int)`
    - `player_damaged(amount: int, damage_type: StringName)`
    - `enemy_attached(mutant_id: StringName, slot_index: int)`
    - `enemy_detached(mutant_id: StringName, slot_index: int, reason: StringName)`
    - `enemy_killed(mutant_id: StringName, hurt_type: StringName, coin_reward: int, energy_reward: float)`
    - `combo_updated(combo_count: int, time_remaining: float)`
    - `run_ended(summary: Dictionary)`

- **RF-03 — Armadura, Invulnerabilidad y Penalización de Velocidad en `CarController`:**
  - Al aplicar un vehículo, inicializa `max_hp` desde `vehicles.json` y `current_hp = max_hp`, emitiendo `player_hp_changed`.
  - `apply_damage(amount: int, reason: StringName, bypass_invuln: bool = false)`:
    - Ignora si `is_crashed` o `is_invulnerable_boost` (gancho para Nitro en `SPEC-003`).
    - Si `not bypass_invuln` y `_invuln_timer > 0.0`, ignora el daño para evitar multi-hits en el mismo frame.
    - Reduce `current_hp = maxi(0, current_hp - amount)`, activa `_invuln_timer = 0.8 s`, aplica factor de velocidad `k_damage_ratio_full = 0.6` (recuperación en `k_slowdown_time = 3.0 s`), emite `player_damaged` y `player_hp_changed`.
    - Si `current_hp <= 0`, fija `is_crashed = true` y emite `player_crashed(reason)`.
  - Expone `occupy_slot(side: int, mutant: Node3D) -> int` (asignando `LF/LB` si `side < 0`, `RF/RB` si `side > 0`), `release_slot(slot_idx: int)` y `get_attached_mutants_on_side(side: int) -> Array`.

- **RF-04 — Obstáculos y `ObstacleSpawner` con *Object Pooling*:**
  - 4 arquetipos *greybox* precalentados en `PoolManager` (`obs_wrecked_car: 24`, `obs_wrecked_truck: 12`, `obs_concrete_barrier: 18`, `obs_road_barricade: 12`).
  - Al emitirse `chunk_spawned(chunk)`, solo genera obstáculos en tramos rectos (`chunk_kind == STRAIGHT`), respetando un margen libre de `15.0 m` al inicio/fin cuando hay esquinas cercanas y garantizando siempre un pasillo libre `≥ 5.5 m` dentro del ancho útil de `24.0 m`.
  - Progresión de dificultad de patrones según distancia de carrera (`easy_guide` → `easy` → `normal` → `hard` → `veryhard` infinito).
  - Al emitirse `chunk_released(chunk)`, devuelve automáticamente al `PoolManager` todos los obstáculos asociados a ese chunk.

- **RF-05 — Colisión Vehículo-Obstáculo (Frontal vs. Raspado Lateral):**
  - Se evalúa de forma determinista contra obstáculos activos en estado `IDLE` alrededor del coche en `_physics_process`.
  - **Choque frontal** (`|dx| < (car_half_w + obs_half_w) * 0.6`): inflige `1` de daño (`ByObstacle`), pasa el obstáculo a `FLYING` (sale despedido con arco parabólico sin instanciar nodos) y aplica trauma de cámara.
  - **Roce / raspado lateral** (`(car_half_w + obs_half_w) * 0.6 <= |dx| <= car_half_w + obs_half_w + 0.35`): **0 daño** al vehículo y dispara el raspado de mutantes adheridos en el costado correspondiente (`side = signi(obs_local_x)`).

- **RF-06 — Mutantes (18 Definiciones, 3 Arquetipos y Máquina de Estados):**
  - Pool único `mutant_unit` (prewarm `28`, superior a `_mutantsSize = 20` para holgura en transiciones) configurado dinámicamente con color/escala/stats según su entrada en `mutants.json`.
  - Estados (`MutantState`): `PATROL`, `ALERT`, `JUMP`, `HANG`, `ATTACK_WINDUP`, `ATTACK`, `THROWN_OUT`, `DEAD`.
  - **Comportamiento por arquetipo:**
    - *Jumper* (`WanderMutant`, `LuckyMutant`, `Mutant_lv1..3`, `Mutant_R_lv1..3`): al entrar en `alarm_range` (`60–80 m`, o proximidad directa si `alarm_range < 0`), corre e intenta saltar (`jump_speed`, `jump_distance_max`) a un slot lateral libre (`LF/LB/RF/RB`). Una vez en `HANG`, aplica torsión lateral según `drag_attack_levels` hacia su lado; si `|CarController.mutant_tip_roll_deg| >= 75.0°`, dispara `player_crashed(&"ByJumper")`.
    - *Claw / ThickArmor* (`BigMutant_lv1..3`, `BigMutant_R_lv1..3`): salta a un slot libre; en `HANG`, alterna espera (`attack_interval = 3.5 s / 3.0 s`) → `ATTACK_WINDUP` (`0.5 s` con indicador visual rojo/parpadeo) → `ATTACK` (`apply_damage(1, &"ByClaw")`).
    - *Bomber / Explosion* (`BombMutant_lv1..3`, `BigBombMutant_lv1`): `jump_distance_max = 0`; camina/corre por la calzada (`run_speed = 10.0 m/s`). Al chocar con el vehículo detona (`1 HP` para `BombMutant_lv1..3`, `999999` muerte instantánea para `BigBombMutant_lv1` con `bypass_invuln = true`, causa `&"ByExplosion"`). Si el vehículo pasa a `≤ 4.5 m` lateral sin recibir impacto y rebasa al Bomber, emite `perfect_action_triggered(&"miss_explosion")` (`+3 SC`).
  - **Regeneración `_R`:** las variantes con `regen_enabled == true` recuperan `regen_hp_per_sec` tras transcurrir `regen_delay` segundos desde el último daño recibido.
  - **Atropello frontal (`Roadkill`):** impactar de frente con cualquier *Jumper* o *Claw* que siga en suelo (`PATROL`/`ALERT`) lo elimina al instante (`HurtType = &"collide"`), lo lanza en estado `THROWN_OUT` y otorga `coin_reward` + `energy_reward`.

- **RF-07 — Mecánica de Raspado Lateral (únicamente Obstáculos) y Expulsión Centrífuga en Giros de 90°:**
  - **Raspado lateral contra obstáculos:** Al producirse un roce lateral contra un obstáculo en `side` (`-1` izquierda, `+1` derecha), `CombatManager` expulsa todos los mutantes en los 2 slots de ese costado (`LF/LB` o `RF/RB`). El contacto con el guardarraíl lateral (`guardrail_scraped`) **NO** expulsa mutantes.
  - **Expulsión centrífuga en giros de 90°:** Al ejecutarse un giro de 90° (`corner_turn_executed(direction, is_perfect)`), todos los mutantes adheridos en el costado contrario al giro (`slot_side == -direction`, por ejemplo lado izquierdo al girar a la derecha) salen volando (`HurtType = &"thrown_out"`). Los mutantes en el lado interior permanecen adheridos.
  - En ambos casos de expulsión: si un *Claw* estaba en `ATTACK_WINDUP`, emite `perfect_action_triggered(&"break_attack")` (`+3 SC`); en raspado contra obstáculo sin `break_attack`, emite `perfect_action_triggered(&"scratch_mutant")` (`+1 SC`). Los mutantes pasan a `THROWN_OUT` otorgando su `coin_reward` y `energy_reward`.

- **RF-08 — `MutantSpawner` por Distancia y Dificultad:**
  - Al iniciar carrera (`reset_run()`): genera los 3 `start_ground_mutants` (`2× Mutant_lv1`, `1× BigMutant_lv1`) después del tramo inicial seguro (`> 110 m`).
  - Spawns especiales (`SpecialLevelData`): inyecta `LuckyMutant` en las 5 ventanas (`50m+750m`, `800m+1500m`, `3000m+300m`, `4300m+400m`, `9700m+500m`).
  - Curva principal de 13 tiers (`200 m` hasta `19,300+ m`): selecciona el tier activo según `distance_meters`, respeta `interval_min..interval_max` (con decrecimiento progresivo) y las probabilidades porcentuales exactas de `GDD_Reference.md`.
  - Nunca spawnea dentro de chunks de esquina ni sobre posiciones ocupadas por obstáculos activos.

- **RF-09 — Combo, Estadísticas de Carrera y Flujo de *Game Over*:**
  - `CombatManager` gestiona el contador de combo con ventana `_comboTimeInterval = 2.0 s` (`ComboData`): cada baja dentro de la ventana incrementa `combo_count` y reinicia el temporizador.
  - Acumula `run_coins` (`SC` de kills + bonos `PERFECT`: `scratch_mutant=1`, `drift=2`, `break_attack=3`, `miss_explosion=3`), `run_kills`, `max_combo`, `run_energy` y `best_distance` de sesión.
  - Al dispararse `player_crashed(reason)`: tras una pausa dramática breve (`0.6 s`), emite `run_ended(summary)` y muestra `GameOverOverlay` con:
    - Mensaje contextual del APK (`Flipped over!`, `The Claw strikes!`, `Bombers explode on impact!`, `Car needs more armor!`, `Missed the turn!`).
    - Distancia (`m` y `mi`), mejor distancia de sesión, mutantes eliminados, combo máximo y monedas `SC` obtenidas.
    - Botón `Play Again [R]` que reinicia carrera, vehículo, pista, obstáculos, mutantes y UI con `runtime_allocations == 0`.

---

### 4. Requisitos No Funcionales

- **RNF-01 (*Zero GC Spikes*):** `PoolManager.runtime_allocations == 0` para chunks, obstáculos y mutantes durante carreras largas (`> 20,000 m`) y reinicios múltiples.
- **RNF-02 (Tipado estático estricto):** Todo script GDScript usa `class_name` y tipado explícito; 0 errores y 0 warnings en Godot `4.8.stable`.
- **RNF-03 (Determinismo y anti-tunneling):** Chequeo continuo de distancia/colisión en `_physics_process` + cajas `Area3D`/`CharacterBody3D` en capas `4` (`Obstacles`) y `5` (`Mutants`) listas para proyectiles en `SPEC-003`.
- **RNF-04 (Compatibilidad con *Floating Origin*):** `ObstacleSpawner` y `MutantSpawner` desplazan todos los elementos activos en pista al recibir `origin_shifted`.
- **RNF-05 (No regresión):** `tools/verify_spec001.gd` continúa pasando al 100%.

---

### 5. Casos Borde

| ID | Escenario | Comportamiento Esperado |
|---|---|---|
| `CB-01` | Los 4 slots del vehículo ocupados cuando intenta saltar un 5.º mutante | El mutante no se adhiere; si entra en colisión frontal es atropellado o esquivado sin errores. |
| `CB-02` | Mutantes en `HANG` durante un giro de 90° (`AUTO_CORNERING`) | Los mutantes del lado contrario al giro (`slot_side == -direction`) salen despedidos al instante por fuerza centrífuga (`THROWN_OUT`); los del lado interior permanecen en sus slots y se pausa la escalada letal a `75°` durante el arco. |
| `CB-03` | Dos impactos en el mismo frame (obstáculo + Bomber, o 2 obstáculos) | La ventana de invulnerabilidad (`0.8 s`) evita pérdida múltiple en un tick, salvo daño letal instantáneo (`999999` de `BigBombMutant_lv1`). |
| `CB-04` | Jumpers colgados simultáneamente a izquierda y derecha | Sus fuerzas de vuelco se balancean parcialmente; dos Jumpers del mismo lado duplican el empuje hacia `75°`. |
| `CB-05` | Rama descartada en `CornerT` | `chunk_released` recicla de inmediato los obstáculos vinculados a esos chunks sin fugas. |
| `CB-06` | *Floating Origin* con mutantes en aire/suelo y obstáculos volando | Todos los nodos activos en pista reciben `delta_shift` junto con el jugador y la carretera. |
| `CB-07` | Reinicio desde `GameOverOverlay` (`Play Again` / `R`) | Libera 100% de obstáculos/mutantes, vacía los 4 slots, resetea `current_hp`, `mutant_tip_roll_deg = 0`, combo y spawners con `runtime_allocations == 0`. |
| `CB-08` | Cambio de vehículo en caliente (`V`) durante pruebas | Actualiza `max_hp`, `current_hp = max_hp` y reposiciona los 4 `MonsterSlot*` sin romper mutantes si hay slots ocupados. |

---

### 6. Criterios de Aceptación Verificables

- **CA-01:** `obstacles.json` y `mutants.json` cargan y validan en `DataManager` con las 18 variantes de mutantes y los 13 tiers de oleadas exactos.
- **CA-02:** Los obstáculos aparecen en tramos rectos con carril libre `≥ 5.5 m`, nunca dentro de intersecciones, y se reciclan al 100% con `runtime_allocations == 0`.
- **CA-03:** Choque frontal con obstáculo resta `1 HP`, ralentiza temporalmente y lanza el obstáculo (`FLYING`); al llegar a `0 HP` dispara `player_crashed(&"ByObstacle")`.
- **CA-04:** Atropello frontal de mutantes en carretera los elimina, suma `SC`/energía e incrementa el combo dentro de `2.0 s`.
- **CA-05:** `Jumper` adherido inclina el coche hasta `75°` (`ByJumper`); raspar el guardarraíl NO lo expulsa, raspar el costado correspondiente contra un obstáculo lo expulsa con `0` daño al vehículo (`PERFECT SCRATCH_MUTANT`), y girar 90° en dirección contraria al costado adherido lo expulsa por fuerza centrífuga (`thrown_out`).
- **CA-06:** `Claw` adherido entra en `ATTACK_WINDUP` y resta `1 HP` cada `3.0–3.5 s` (`ByClaw` al llegar a `0 HP`); rasparlo durante `ATTACK_WINDUP` dispara `PERFECT BREAK_ATTACK`.
- **CA-07:** `BombMutant` resta `1 HP`, `BigBombMutant_lv1` mata al instante (`ByExplosion`), y rebasarlo a `≤ 4.5 m` sin chocar dispara `PERFECT MISS_EXPLOSION`.
- **CA-08:** Simulación headless de `0 m → 20,000 m` recorre los 13 tiers (`0-1`..`12-`), verifica regeneración `_R` y mantiene `PoolManager.runtime_allocations == 0` durante toda la corrida y tras 5 reinicios.
- **CA-09:** `GameOverOverlay` muestra los datos de carrera correctos, y tanto `tools/verify_spec001.gd` como `tools/verify_spec002.gd` pasan al 100% con 0 errores y 0 warnings en Godot `4.8.stable`.

---

## Parte B — PLAN

### 1. Estructura de Archivos a Crear / Extender en `src/mutant-roadkill-remaster/`

```text
src/mutant-roadkill-remaster/
├── core/
│   ├── event_bus.gd                  [EXTENDER: señales de combate, chunks y Game Over]
│   └── data_manager.gd               [EXTENDER: carga y validación de obstacles.json y mutants.json]
├── data/
│   ├── obstacles.json                [NUEVO]
│   └── mutants.json                  [NUEVO]
├── gameplay/
│   ├── combat/
│   │   └── combat_manager.gd         [NUEVO: combo, run stats, slots/raspado y Game Over]
│   ├── obstacles/
│   │   ├── obstacle.gd               [NUEVO: PoolableNode3D]
│   │   ├── obstacle_spawner.gd       [NUEVO: patrones por dificultad + colisión frontal/lateral]
│   │   ├── obs_wrecked_car.tscn      [NUEVO]
│   │   ├── obs_wrecked_truck.tscn    [NUEVO]
│   │   ├── obs_concrete_barrier.tscn [NUEVO]
│   │   └── obs_road_barricade.tscn   [NUEVO]
│   ├── mutants/
│   │   ├── mutant.gd                 [NUEVO: PoolableNode3D + FSM + regen _R]
│   │   ├── mutant.tscn               [NUEVO]
│   │   └── mutant_spawner.gd         [NUEVO: 13 tiers + LuckyMutant + start_ground]
│   ├── track/
│   │   └── track_generator.gd        [EXTENDER: chunk_spawned/released + consulta chunk por distancia]
│   ├── vehicle/
│   │   └── car_controller.gd         [EXTENDER: HP, invuln, slowdown, slots y tip roll]
│   ├── greybox_main.gd               [EXTENDER: integrar CombatManager, Spawners y GameOverOverlay]
│   └── greybox_main.tscn             [EXTENDER]
└── ui/
    ├── debug_hud.gd / .tscn          [EXTENDER: HP, slots, combo/kills/SC, tecla debug K]
    ├── game_over_overlay.gd          [NUEVO]
    └── game_over_overlay.tscn        [NUEVO]
```

### 2. Decisiones Prácticas de Diseño (Confirmadas)
- **Raspado lateral exclusivo contra obstáculos:** Únicamente rozar la banda lateral de un obstáculo en la calzada (sin choque frontal) expulsa a los mutantes adheridos en ese lado sin dañar la armadura. El guardarraíl lateral no expulsa mutantes.
- **Expulsión centrífuga en curvas de 90°:** Girar 90° en dirección `direction` expulsa por fuerza centrífuga (`THROWN_OUT`) a los mutantes adheridos en el lado opuesto (`-direction`), mientras los del lado interior permanecen sujetos.
- **Tecla temporal de depuración `[K]`:** Durante `SPEC-002` (antes de implementar las armas en `SPEC-003`), pulsar `K` en el teclado aplica daño directo (`25` HP) al primer mutante adherido para poder probar manualmente el daño por HP y la regeneración de las variantes `_R` en la escena *greybox*.
- **Torsión lateral pulsada y alternada de *Jumpers*:** Al colgarse un *Jumper*, inclina visualmente el vehículo hacia su mismo costado en tirones progresivos seguidos de recuperación a 4 ruedas y una pausa decreciente antes de alcanzar los `75°` de vuelco; si hay *Jumpers* en ambos costados, se turnan lado a lado para balancear el coche en lugar de anularse.
- **Movimiento pasivo de *Bombers*:** Los mutantes explosivos (`BombMutant_*` y `BigBombMutant_lv1`) patrullan la calzada a velocidad reducida (`0.6 m/s`, más lentos que los *Wander*) sin perseguir ni alinearse lateralmente al vehículo, garantizando una ventana justa de esquiva (*near-miss*).

---

## Parte C — TASKS (Ordenadas por Dependencias)

- [x] **`T-01` — Datos JSON y `DataManager`:** crear `data/obstacles.json` y `data/mutants.json` y extender `core/data_manager.gd` con getters tipados y validación.
- [x] **`T-02` — `EventBus` y hooks en `TrackGenerator`:** añadir las 9 señales nuevas en `core/event_bus.gd` y emitir `chunk_spawned` / `chunk_released` desde `TrackGenerator`.
- [x] **`T-03` — Salud, Invulnerabilidad y Slots en `CarController`:** implementar `current_hp`/`max_hp`, `apply_damage()`, slowdown temporal (`×0.6` en `3.0 s`), gestión de los 4 slots `MonsterSlot*` y actualización dinámica de `mutant_tip_roll_deg`.
- [x] **`T-04` — `Obstacle` y 4 Escenas *Greybox*:** implementar `gameplay/obstacles/obstacle.gd` (estados `IDLE` / `FLYING` con física parabólica sin GC) y las 4 escenas `.tscn` en Layer 4 (`Obstacles`).
- [x] **`T-05` — `ObstacleSpawner` y Detección Frontal/Roce:** implementar spawn por patrones progresivos ligado a `chunk_spawned`/`chunk_released`, soporte *Floating Origin* y discriminación frontal vs. raspado lateral.
- [x] **`T-06` — `Mutant` (FSM + 18 Variantes + Regen `_R`):** implementar `gameplay/mutants/mutant.gd` y `mutant.tscn` en Layer 5 (`Mutants`) cubriendo `Jumper`, `Claw`, `Bomber`, atropello frontal y `THROWN_OUT`.
- [x] **`T-07` — `MutantSpawner` (13 Tiers + `LuckyMutant`):** implementar `gameplay/mutants/mutant_spawner.gd` con `start_ground_mutants`, `SpecialLevelData` y curva `MutantLevelData` (`200 m → 19,300+ m`).
- [x] **`T-08` — `CombatManager`, Combo y Raspado:** implementar `gameplay/combat/combat_manager.gd` coordinando raspado lateral, `ComboData` (`2.0 s`), SC, récords y flujo de muerte.
- [x] **`T-09` — `GameOverOverlay` y Extensión de `DebugHUD`:** crear `ui/game_over_overlay.tscn/.gd` y actualizar `ui/debug_hud.tscn/.gd` con HP, slots, combo/SC y tecla `[K]`.
- [x] **`T-10` — Integración en `greybox_main`:** conectar nodos, señales y *Floating Origin* de obstáculos y mutantes en `greybox_main.tscn/.gd`.
- [x] **`T-11` — Verificación Integral (`Verify`):** crear y ejecutar `tools/verify_spec002.gd` (validando `CA-01`..`CA-09` y recorrido `0 → 20,000 m` con `runtime_allocations == 0`) y re-ejecutar `tools/verify_spec001.gd` sin regresiones.

---

## Parte D — VERIFY (Protocolo de Validación)

1. `HOME=/tmp/godot_verify godot --headless --path src/mutant-roadkill-remaster --import --quit` (0 errores, 0 warnings).
2. `HOME=/tmp/godot_verify godot --headless --path src/mutant-roadkill-remaster -s ../../tools/verify_spec001.gd` (regresión 100% PASS).
3. `HOME=/tmp/godot_verify godot --headless --path src/mutant-roadkill-remaster -s ../../tools/verify_spec002.gd` (validación `CA-01`..`CA-09` 100% PASS).
4. Prueba interactiva opcional en el editor (F5) verificando visualmente obstáculos, saltos/ataques de mutantes, raspado lateral y pantalla de *Game Over*.
