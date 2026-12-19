# SPEC-003 — Power-Ups, Armas y *Game Feel*

- **ID:** `SPEC-003`
- **Título:** Power-Ups, Armas y *Game Feel*
- **Estado:** `Aprobada / Cerrada`
- **Metodología:** Spec-Driven Development (SDD) — *Specify → Plan → Tasks → Implement → Verify* (`Context.md`)
- **Dependencias:** [SPEC-000-apk-audit.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/specs/SPEC-000-apk-audit.md) (`Cerrada`), [SPEC-001-base-architecture-greybox.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/specs/SPEC-001-base-architecture-greybox.md) (`Cerrada`), [SPEC-002-combat-obstacles-mutants.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/specs/SPEC-002-combat-obstacles-mutants.md) (`Cerrada`), [GDD_Reference.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/reference/GDD_Reference.md), [ADR-001-arcade-vehicle-and-corner-system.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/adr/ADR-001-arcade-vehicle-and-corner-system.md)

---

## Parte A — SPECIFY

### 1. Objetivo
Dotar al prototipo *greybox* verificado en `SPEC-002` del arsenal completo de **armas del vehículo**, **power-ups activos/pasivos**, **medidor de energía con ruleta**, **coleccionables en pista** y **retroalimentación audiovisual y háptica (*Game Feel*)**, manteniendo la arquitectura *data-driven* y **Zero GC Spikes** (*Object Pooling* estricto).

### 2. Alcance

#### Incluido en `SPEC-003`
- Nuevas tablas *data-driven* en `src/mutant-roadkill-remaster/data/`:
  - `weapons.json`: árbol `InCarWeapon` (*Driver Weapon* Lv1–6: `pistol`..`shortgun2`) y árbol `OnCarWeapon` (*Roof Turret* Lv1–6: `machinegun_01`..`machinegun_06`) con RPM, cargador, daño por impacto, recarga, ángulo, alcance y velocidad de proyectil (`650 m/s`) exactos de `GDD_Reference.md`.
  - `powerups.json`: medidor de energía (`_energyMax`, `_energyPerHundred = 1.0`, pasiva `FastMeter` `1.5×` de Camaro), pesos de ruleta (`Shock 25%`, `InCarWeapon 20%`, `OnCarWeapon 20%`, `NitroBox 15%`, `MoneyBag 10%`, y `RepairKit` determinista cada `[10, 9, 8, 7, 6, 5]` activaciones), spawns garantizados (`CollectiblesLevelData_01`), árboles Lv1–6 de **Nitro Boost**, **Shock**, **Coin Bag** y **Repair Kit**, además de **Super Bomb** (`1,200` daño, radio `100.0 m`, duración `1.0 s`) y parámetros de *game feel* (*hitstop*, cámara Nitro, volúmenes base SFX).
- **Sistema de Armas (`WeaponSystem` + `BulletProjectile` *pooled*):**
  - `InCarWeapon` (*Driver Weapon*): arma temporal equipada al recoger o ganar en ruleta; apunta y dispara automáticamente contra mutantes adheridos en los 4 slots (`MonsterSlotLF/LB/RF/RB`), interrumpiendo `ATTACK_WINDUP` de *Claws* (`PERFECT BREAK ATTACK`) hasta agotar cargador (`ammo`).
  - `OnCarWeapon` (*Roof Turret*): torreta frontal automática sobre el techo; dispara ráfagas de proyectiles `BulletProjectile` (*pooled*) a objetivos dentro del cono frontal (`±25°`, rango `70–75 m`) priorizando *Bombers* y mutantes en calzada antes de que salten.
- **Medidor de Energía, Ruleta y Coleccionables (`CollectiblePickup` + `CollectibleSpawner`):**
  - Acumulación de energía por mutantes eliminados (`energy_reward`), distancia (`1.0` cada `100 m`) y multiplicador `1.5×` en `Camaro`.
  - Al llegar al umbral activo de `_energyMax` (`[60, 90, 100, 110...]`), dispara la ruleta ponderada (o entrega `RepairKit` en el ciclo determinista si procede).
  - Cajas/coleccionables *pooled* en Layer 6 (`Pickups`) sobre tramos rectos seguros (sin aparecer en curvas ni superpuestos a obstáculos), incluyendo las ventanas garantizadas de `GDD_Reference.md`: `claw_vally` (`4,800–6,000 m`, `Shock`), `claw_reward_goldbag` (`6,100–6,500 m`, `MoneyBag`) y `Bomb` (`7,500–8,600 m`, `OnCarWeapon`).
- **Gestor de Power-Ups (`PowerUpManager`):**
  - **Nitro Boost (`Nitrogen`):** activa `is_invulnerable_boost = true`, acelera hasta `nitro_max_speed` (`70–75 m/s` según vehículo), aleja cámara a `nitro_camera_distance` (`26 m` / `20 m` en Hummer) y aumenta FOV; destruye obstáculos al contacto con `0` daño y expulsa mutantes adheridos (`HurtType = &"strike"`).
  - **Shock:** emite pulsos eléctricos cada `0.4 s` durante `4.0–10.0 s` (`9–22` daño por pulso, `HurtType = &"shock"`) afectando mutantes adheridos y cercanos, rompiendo ataques de *Claws* y frenando regeneración `_R`.
  - **Coin Bag (`MoneyBag`):** otorga `+50..+600 SC` inmediatos a `CombatManager.run_coins`.
  - **Repair Kit:** restaura `+1 HP` en `1.0 s` (sin superar `max_hp`) y emite actualización de armadura.
  - **Super Bomb (`[B]`):** consumible activable en carrera; aplica `1,200` de daño (`HurtType = &"bomb"`) a todos los mutantes en `100.0 m`, lanza obstáculos cercanos con onda expansiva y genera *screen shake*.
- **Game Feel (*Zero GC Spikes*):**
  - `VfxPool` (*Object Pooling*): trazadores/balas, destellos de disparo, chispas de raspado, estela de Nitro, anillos/arcos de Shock, explosiones de *Bomber* / *Super Bomb* y destello verde de reparación.
  - *Hitstop* breve configurable (`35 ms`) para impactos pesados (choque frontal, explosión, Super Bomb, muerte), con soporte seguro para simulación *headless* sin distorsionar física determinista.
  - `HapticsManager`: vibración háptica segura (`Input.vibrate_handheld`) en Android ante choques, explosiones, disparos pesados y raspados `PERFECT`.
  - `AudioManager` (Autoload desacoplado conectado a `EventBus`): reproducción *pooled* con formas de onda PCM sintetizadas al inicio en memoria (0 dependencia de audio propietario del APK y 0 GC durante la carrera) para disparos, impacto, raspado, explosión, Nitro, Shock, pickup/ruleta y `PERFECT`.
- **Extensión de `DebugHUD`:**
  - Barra de energía (`Energy: cur / max`) y nivel de ruleta, arma activa + munición restante (`InCar` / `Turret`), estado/temporizador de Nitro o Shock, cargas de `Super Bomb [B]` y selector rápido en debug para probar niveles de mejora (`Lv1..Lv6`) antes del garaje de `SPEC-004`.

#### Excluido explícitamente (reservado a `SPEC-004` / `SPEC-005`)
- Persistencia JSON en disco del progreso, tienda/garaje offline y compra de mejoras/consumibles (`Headstart`, `Revive`, `Bounty Hunter`, `Coin Doubler`).
- Misiones de carrera y recompensas de cofres (`bronze`/`silver`/`gold`).
- HUD artístico definitivo adaptado a *notches*, modelos 3D remasterizados, partículas GPU finales y archivos `.wav`/`.ogg` definitivos.

---

### 3. Requisitos Funcionales

- **RF-01 — Balance de Armas y Power-Ups *Data-Driven* (`weapons.json` + `powerups.json` + `DataManager`):**
  - `DataManager` carga y valida ambos JSON al arrancar, exponiendo getters tipados para niveles `1..6` de `InCarWeapon`, `OnCarWeapon`, `Nitrogen`, `Shock`, `CoinBag`, `RepairKit`, `SuperBomb` y umbrales de energía/ruleta.
  - Cualquier mejora de nivel `1..6` consulta la tabla correspondiente sin valores *hardcodeados* en scripts.

- **RF-02 — Medidor de Energía y Ruleta (`EnergyMeter`):**
  - Al matar un mutante (`EventBus.enemy_killed`), suma `energy_reward` multiplicado por `1.5` si el vehículo activo tiene `passive_buff == "fast_meter"` (`Camaro`).
  - Cada `100.0 m` recorridos (`EventBus.run_distance_updated`) suma `energy_per_hundred` (`1.0`, o `1.5` en Camaro).
  - Al alcanzar `_energyMax[idx]` (progresión `[60, 90, 100, 110, 110, ...]`), reinicia el exceso conservando el remanente, avanza `idx`, emite `energy_changed` y dispara la ruleta ponderada (`Shock 25%`, `InCarWeapon 20%`, `OnCarWeapon 20%`, `NitroBox 15%`, `MoneyBag 10%`), sustituyendo el premio por `RepairKit` cuando toca el intervalo determinista (`10 - level + 1`, mínimo `5`) y `car.current_hp < car.max_hp`.

- **RF-03 — Coleccionables en Carretera (`CollectiblePickup` + `CollectibleSpawner`):**
  - Enlaza con `EventBus.chunk_spawned` / `chunk_released` para colocar cajas en tramos rectos con separación mínima respecto a obstáculos y curvas (`margin_z >= 15.0 m`).
  - Respeta los tramos garantizados del APK (`4,800–6,000 m`: `Shock`; `6,100–6,500 m`: `MoneyBag`; `7,500–8,600 m`: `OnCarWeapon`) además de apariciones aleatorias balanceadas en carrera.
  - Recolección por solapamiento geométrico con el vehículo (`car_hw + pickup_radius`, `car_hl + pickup_radius`), emitiendo `EventBus.collectible_picked(kind)`.

- **RF-04 — Arma del Conductor (`InCarWeapon`):**
  - Se activa temporalmente con munición completa del nivel configurado (`20..26` balas, `110..150` RPM, `10..75` daño por impacto).
  - Mientras tenga munición y el coche no esté en `is_crashed`, detecta mutantes adheridos (`car.get_all_attached()`) dentro del arco lateral (`50°`) y dispara al primer objetivo válido infligiendo daño con `hurt_type = &"shoot"`.
  - Si impacta un `Claw` en `ATTACK_WINDUP` y lo elimina o interrumpe conforme al estado, aplica recompensa/combo vía `CombatManager`; al llegar `ammo == 0` se desactiva limpiamente.

- **RF-05 — Torreta Automática de Techo (`OnCarWeapon` + `BulletProjectile`):**
  - Se activa temporalmente con munición completa del nivel (`55..120` balas, `320..420` RPM, `11..75` daño, rango `70–75 m`, cono frontal `±25°`).
  - Busca el mutante vivo en tierra (`PATROL` / `ALERT`) más cercano dentro del cono frontal y lanza `BulletProjectile` desde `PoolManager` a `650 m/s` (lifetime `0.5 s`).
  - Al impactar un mutante, aplica daño (`hurt_type = &"shoot"`), recicla el proyectil y dispara VFX de impacto; los proyectiles que expiran o rebasan el rango vuelven al *pool* sin liberar nodos.

- **RF-06 — *Power-Ups* Activos (`Nitro`, `Shock`, `MoneyBag`, `RepairKit`, `SuperBomb`):**
  - **Nitro (`Nitrogen`):** durante su duración efectiva (o tanque de energía Nitro `140..250 E` a consumo `20/s`: `7.0..12.5 s`, velocidad `nitro_max_speed`), activa `car.is_invulnerable_boost = true`, ordena a `CarCamera` distancia `nitro_camera_distance` (`26 m` / `20 m`) + FOV adicional, expulsa inmediatamente a cualquier mutante colgado (`HurtType = &"strike"`), destroza obstáculos al contacto (`FLYING`, `0` daño al vehículo) y neutraliza *Bombers* al contacto sin explotar ni herir al jugador.
  - **Shock:** durante `4.0..10.0 s` (niveles `1..6`), emite pulsos cada `0.4 s` dañando (`9..22` dmg, `HurtType = &"shock"`) a todos los mutantes adheridos y a los mutantes en pista dentro de un radio cercano (`12.0 m`).
  - **MoneyBag:** suma `50 / 200 / 300 / 400 / 500 / 600 SC` a `CombatManager.run_coins` al instante.
  - **RepairKit:** inicia una restauración de `1.0 s` que suma `+1 HP` (`current_hp = mini(max_hp, current_hp + 1)`), emitiendo `EventBus.player_hp_changed`.
  - **Super Bomb (`[B]`):** si hay cargas disponibles (`>= 1` al iniciar la prueba o recogida), al activarse consume 1 carga, aplica `1,200` de daño (`HurtType = &"bomb"`) a todos los mutantes activos en `100.0 m`, lanza los obstáculos activos en radio `100.0 m` y emite `super_bomb_triggered`.

- **RF-07 — *VfxPool* (*Object Pooling* para Efectos Visuales):**
  - Precalienta efectos en `PoolManager` durante `_ready()` (`muzzle_flash`, `impact_spark`, `explosion_burst`, `shock_ring`, `nitro_flame`, `repair_pulse`).
  - Todos los efectos son nodos ligeros auto-reciclables por temporizador (`PoolableNode3D`) sin `GPUParticles3D` costosos ni `queue_free()` en caliente.

- **RF-08 — `AudioManager` y `HapticsManager` Desacoplados:**
  - `AudioManager` escucha `EventBus` (`weapon_fired`, `enemy_killed`, `player_damaged`, `player_crashed`, `perfect_action_triggered`, `collectible_picked`, `powerup_activated`, `super_bomb_triggered`) y reproduce clips PCM generados en el arranque usando un *pool* fijo de `AudioStreamPlayer`.
  - `HapticsManager` dispara pulsos cortos vía `Input.vibrate_handheld(ms)` exclusivamente cuando `OS.has_feature("mobile")` o modo táctil activo, con umbral mínimo entre vibraciones.

- **RF-09 — *Hitstop* Configurable:**
  - `CombatManager` o `GreyboxMain` aplica un breve *hitstop* (`~0.035 s`) en colisiones pesadas o `SuperBomb`, escalando el *step* visual/tiempo de reacción sin afectar los contadores *headless* ni provocar bloqueos permanentes al reiniciar.

- **RF-10 — Extensión de `DebugHUD` y Controles Temporales de Prueba:**
  - Añade a la telemetría de `DebugHUD`: barra/lectura de energía, nivel de mejoras simulado (`Upgrade Lv1..6` ciclable con `[U]`), arma y munición activa, estado de `Nitro`/`Shock`, y botón/tecla `[B]` (*Super Bomb*) más `[G]` (ciclar/probar *power-up* directo en etapa de desarrollo si el usuario desea probarlo al instante).

---

### 4. Requisitos No Funcionales
- **RNF-01 — Zero GC Spikes:** `PoolManager.runtime_allocations == 0` durante una carrera completa con armas disparando, proyectiles a `650 m/s`, *Nitro*, *Shock*, *VfxPool* y `SuperBomb`, más `>= 5` reinicios seguidos.
- **RNF-02 — Tipado Estricto y Desacoplamiento:** Todo script en `src/` usa tipado estático explícito; `AudioManager`, `VfxPool`, `HapticsManager` y `DebugHUD` se comunican por `EventBus` sin acoplar el gameplay al audio ni a UI.
- **RNF-03 — Propiedad Intelectual Limpia:** Prohibido copiar binarios de audio/textura del APK; los sonidos *placeholder* de `SPEC-003` serán generados proceduralmente en código GDScript al iniciar.

---

### 5. Casos Borde (`CB`)
- **CB-01 — Curvas de 90° con `Nitro` o armas activas:** Durante `AUTO_CORNERING` en curvas, los proyectiles y `CollectibleSpawner` no deben generar colecciones ni spawns fuera de la calzada; `Nitro` mantiene su estado sin expulsar al coche de la curva Bezier ni alterar la validez del `Swipe`.
- **CB-02 — Carga o cambio de arma ya activa:** Recoger `InCarWeapon` o `OnCarWeapon` cuando el mismo tipo ya está activo recarga la munición al máximo de su nivel sin duplicar instancias ni perder balas innecesariamente.
- **CB-03 — `RepairKit` con armadura al 100%:** Si toca `RepairKit` en el ciclo determinista mientras `current_hp == max_hp`, la ruleta otorga el premio estándar ponderado en su lugar (sin desperdiciar la curación ni superar `max_hp`).
- **CB-04 — `Shock` o `Nitro` sobre *Claw* en `ATTACK_WINDUP`:** Si el pulso de `Shock` o el embate de `Nitro` expulsa o mata a un *Claw* mientras prepara su golpe, se cancela el ataque de forma segura y se respeta el combo/recompensa.
- **CB-05 — `BulletProjectile` con vehículo veloz / *Floating Origin*:** Al ocurrir `EventBus.origin_shifted`, tanto los proyectiles activos como los coleccionables y VFX activos deben trasladarse con `delta_shift` para no teletransportarse.
- **CB-06 — Reinicio rápido en medio de `Nitro`, `Shock`, `Hitstop` o recarga:** `restart_run()` restaura `is_invulnerable_boost = false`, apaga armas/power-ups activos, restablece cámara, energía, ruleta y recicla todos los proyectiles, coleccionables y VFX al *pool*.

---

### 6. Criterios de Aceptación Verificables (`CA`)
- **`CA-01` (Tablas JSON):** `DataManager` carga y valida `weapons.json` (`6` niveles de `InCarWeapon`, `6` niveles de `OnCarWeapon`) y `powerups.json` (`6` niveles de `Nitrogen`, `Shock`, `CoinBag`, `RepairKit`, más `SuperBomb` y pesos de ruleta).
- **`CA-02` (Energía y Ruleta):** Matar mutantes y recorrer distancia llena el medidor (`1.5×` más rápido en `Camaro`) y al cruzar `_energyMax[0] = 60` dispara la ruleta ponderada (y dispara `RepairKit` exactamente en el intervalo determinista cuando `current_hp < max_hp`).
- **`CA-03` (*Driver Weapon* `InCarWeapon`):** Al activar `InCarWeapon`, dispara automáticamente sobre mutantes adheridos en los slots, reduciendo munición hasta `0` e hiriendo/eliminando incluso a variantes *Claw* o *Jumper* colgados.
- **`CA-04` (*Roof Turret* `OnCarWeapon`):** Al activar `OnCarWeapon`, dispara `BulletProjectile` *pooled* dentro del cono `±25°` a `650 m/s`, eliminando *Bombers* y mutantes delante del vehículo antes del contacto sin fugas de nodos.
- **`CA-05` (*Nitro Boost*):** Activar `Nitro` sube la velocidad hacia `nitro_max_speed`, fija `is_invulnerable_boost = true`, aleja la cámara (`nitro_camera_distance`), expulsa mutantes adheridos (`strike`), destruye obstáculos sin daño al vehículo y sobrevive a *Bombers* sin perder HP.
- **`CA-06` (*Shock*):** Activar `Shock` emite pulsos cada `0.4 s` durante la duración del nivel (`4.0..10.0 s`), dañando mutantes adheridos y cercanos (`HurtType = &"shock"`) hasta expulsarlos o eliminarlos.
- **`CA-07` (*CoinBag*, *RepairKit* y *SuperBomb*):** `CoinBag` suma `SC` exactos al contador; `RepairKit` recupera `+1 HP` en `1.0 s` sin pasar `max_hp`; `SuperBomb` elimina mutantes y lanza obstáculos en radio `100 m`.
- **`CA-08` (Coleccionables garantizados + *Floating Origin*):** `CollectibleSpawner` genera pickups en tramos rectos seguros (incluyendo `4,800–6,000 m`, `6,100–6,500 m` y `7,500–8,600 m`) y traslada correctamente proyectiles, pickups y VFX ante `origin_shifted`.
- **`CA-09` (*Game Feel* Zero-GC + Audio):** `AudioManager` genera sus clips PCM en inicialización sin errores, `VfxPool` se activa ante disparos/choques/explosiones/Nitro/Shock, y `PoolManager.runtime_allocations == 0` en un recorrido completo con armas, power-ups y `5` reinicios.
- **`CA-10` (No regresión):** `verify_spec001.gd` y `verify_spec002.gd` siguen pasando al 100%.

---

## Parte B — PLAN

### 1. Arquitectura y Mapa de Archivos (`SPEC-003`)

#### Señales nuevas en `core/event_bus.gd`
- `energy_changed(current_energy: float, max_energy: float, fill_tier: int)`
- `powerup_roulette_awarded(reward_id: StringName, level: int)`
- `powerup_activated(powerup_id: StringName, duration_or_ammo: float)`
- `powerup_ended(powerup_id: StringName)`
- `weapon_fired(weapon_type: StringName, ammo_left: int, ammo_max: int)`
- `weapon_ammo_changed(weapon_type: StringName, ammo_left: int, ammo_max: int)`
- `super_bomb_triggered(origin: Vector3, kills_in_blast: int)`
- `collectible_picked(kind_id: StringName)`

#### Estructura de archivos nuevos y modificados
```text
src/mutant-roadkill-remaster/
├── project.godot                          [EXTENDER: Autoload AudioManager / HapticsManager]
├── core/
│   ├── data_manager.gd                    [EXTENDER: carga y getters de weapons.json y powerups.json]
│   ├── event_bus.gd                       [EXTENDER: 8 señales SPEC-003]
│   ├── input_manager.gd                   [EXTENDER: debug_super_bomb [B], debug_cycle_upgrade [U], debug_trigger_powerup [G]]
│   ├── audio_manager.gd                   [NUEVO: Autoload SFX PCM procedural + pool AudioStreamPlayer]
│   └── haptics_manager.gd                 [NUEVO: Autoload háptica móvil segura]
├── data/
│   ├── weapons.json                       [NUEVO: InCarWeapon Lv1..6 + OnCarWeapon Lv1..6]
│   └── powerups.json                      [NUEVO: Energía, Ruleta, Nitro, Shock, CoinBag, RepairKit, SuperBomb, VFX/Hitstop]
├── gameplay/
│   ├── weapons/
│   │   ├── bullet_projectile.gd           [NUEVO: PoolableNode3D 650 m/s]
│   │   ├── bullet_projectile.tscn         [NUEVO]
│   │   └── weapon_system.gd               [NUEVO: lógica InCarWeapon + OnCarWeapon]
│   ├── powerups/
│   │   ├── collectible_pickup.gd          [NUEVO: PoolableNode3D en Layer 6]
│   │   ├── collectible_pickup.tscn        [NUEVO]
│   │   ├── collectible_spawner.gd         [NUEVO: spawns en rectas + ventanas garantizadas]
│   │   └── powerup_manager.gd             [NUEVO: EnergyMeter, Ruleta, Nitro, Shock, CoinBag, RepairKit, SuperBomb]
│   ├── vfx/
│   │   ├── vfx_effect.gd                  [NUEVO: PoolableNode3D escalable por tipo]
│   │   ├── vfx_effect.tscn                [NUEVO]
│   │   └── vfx_pool.gd                    [NUEVO: spawn y shift de VFX]
│   ├── vehicle/
│   │   ├── car_controller.gd              [EXTENDER: velocidad Nitro, passive_buff FastMeter, reset estado boost]
│   │   └── car_camera.gd                  [EXTENDER: zoom-out nitro_camera_distance + FOV Nitro]
│   ├── obstacles/
│   │   └── obstacle_spawner.gd            [EXTENDER: consulta destrucción con Nitro y onda expansiva SuperBomb]
│   ├── combat/
│   │   └── combat_manager.gd              [EXTENDER: hitstop breve, carga SuperBomb inicial/run, enlace con PowerUpManager]
│   ├── greybox_main.gd / .tscn            [EXTENDER: integrar WeaponSystem, PowerUpManager, CollectibleSpawner, VfxPool]
└── ui/
    └── debug_hud.gd / .tscn               [EXTENDER: barra de energía, arma/munición, estado Nitro/Shock, SuperBomb [B], nivel [U]]
```

### 2. Decisiones Confirmadas de Diseño
1. **Curvas de 90° durante *Nitro Boost*:** **Opción A (Asistido automático)** — durante Nitro, el vehículo ejecuta automáticamente el giro al acercarse a una intersección (manteniendo válido el *swipe* manual previo).
2. **Activación de *Power-Ups* (Ruleta y Cajas):** **Opción A (Activación inmediata)** — `Nitro`, `Shock`, `InCarWeapon`, `OnCarWeapon`, `CoinBag` y `RepairKit` se activan al instante al obtenerse; únicamente `Super Bomb` requiere activación manual (`[B]`).
3. **Curva `Shock` Lv3 y teclas de prueba *Greybox*:** `Shock` Lv3 corregido a **`11 dmg / 6.0 s`** (suavizado entre Lv2 `10 / 5.5 s` y Lv4 `12 / 6.5 s`), con teclas de prueba temporal `[U]` (nivel `Lv1..6`), `[G]` (ciclar *power-up*) y `[B]` (*Super Bomb*).

---

## Parte C — TASKS (Ordenadas por Dependencias)

- [x] **`T-01` — Tablas JSON y `DataManager`:** crear `data/weapons.json` y `data/powerups.json` y extender `core/data_manager.gd` con carga y getters tipados.
- [x] **`T-02` — Señales `EventBus` e `InputManager`:** añadir las 8 señales nuevas de `SPEC-003` en `core/event_bus.gd` y los atajos de prueba `[B]`, `[U]`, `[G]` en `core/input_manager.gd`.
- [x] **`T-03` — `CarController`, `CarCamera` y `ObstacleSpawner` para Nitro/SuperBomb:** añadir soporte de velocidad Nitro, `passive_buff` (`FastMeter`), zoom-out de cámara (`nitro_camera_distance`), destrucción de obstáculos en `Nitro` y onda expansiva de `SuperBomb`.
- [x] **`T-04` — `BulletProjectile` y `WeaponSystem`:** implementar proyectil *pooled* a `650 m/s`, `InCarWeapon` (apuntando a los 4 slots) y `OnCarWeapon` (torreta con cono `±25°` y rango `70–75 m`).
- [x] **`T-05` — `CollectiblePickup` y `CollectibleSpawner`:** crear escena/script *pooled* en Layer 6 (`Pickups`) y generador ligado a `TrackGenerator` respetando rectas y los 3 tramos garantizados de `CollectiblesLevelData_01`.
- [x] **`T-06` — `PowerUpManager` (`EnergyMeter`, Ruleta y Habilidades):** implementar acumulación de energía, ruleta ponderada + `RepairKit` determinista, `Nitro`, `Shock` (pulsos cada `0.4 s`), `CoinBag`, `RepairKit` y `SuperBomb` (`1,200 dmg / 100 m`).
- [x] **`T-07` — `VfxPool` (*Object Pooling*):** crear `vfx_effect.tscn/.gd` y `vfx_pool.gd` con prewarm en `PoolManager` y soporte de *Floating Origin*.
- [x] **`T-08` — `AudioManager` y `HapticsManager`:** crear ambos Autoloads conectados a `EventBus` con síntesis PCM en memoria al inicio y háptica móvil condicional.
- [x] **`T-09` — *Hitstop* y extensión de `CombatManager`:** añadir *hitstop* breve limpio en impactos pesados e integrar flujo de energía/monedas con `PowerUpManager`.
- [x] **`T-10` — Extensión de `DebugHUD`:** mostrar barra de energía, munición de armas, temporizador de Nitro/Shock, cargas `[B]`, nivel simulado `[U]` y atajo `[G]`.
- [x] **`T-11` — Integración en `greybox_main`:** enlazar nodos, *Floating Origin* (`WeaponSystem`, `CollectibleSpawner`, `VfxPool`) y flujo de `restart_run()`.
- [x] **`T-12` — Verificación Integral (`Verify`):** crear `tools/verify_spec003.gd` cubriendo `CA-01`..`CA-10` y re-ejecutar `verify_spec001.gd` y `verify_spec002.gd` sin regresiones ni asignaciones en runtime (`runtime_allocations == 0`).

---

## Parte D — VERIFY (Protocolo de Validación)

1. `HOME=/tmp/godot_verify godot --headless --path src/mutant-roadkill-remaster --import --quit` (0 errores, 0 warnings).
2. `HOME=/tmp/godot_verify godot --headless --path src/mutant-roadkill-remaster -s ../../tools/verify_spec001.gd` (`ALL CHECKS PASSED`).
3. `HOME=/tmp/godot_verify godot --headless --path src/mutant-roadkill-remaster -s ../../tools/verify_spec002.gd` (`ALL CHECKS PASSED`).
4. `HOME=/tmp/godot_verify godot --headless --path src/mutant-roadkill-remaster -s ../../tools/verify_spec003.gd` (`CA-01`..`CA-10` 100% PASS, `runtime_allocations == 0`).
5. Prueba interactiva en Godot (`F5`) verificando armas, medidor/ruleta, Nitro, Shock, Super Bomb `[B]` y audio/VFX.
