# SPEC-004 — Economía Offline, Garaje y UI Responsiva

- **ID:** `SPEC-004`
- **Título:** Economía Offline, Garaje y UI Responsiva
- **Estado:** `Borrador / Pendiente de Aprobación`
- **Metodología:** Spec-Driven Development (SDD) — *Specify → Plan → Tasks → Implement → Verify* (`Context.md`)
- **Dependencias:** [SPEC-000-apk-audit.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/specs/SPEC-000-apk-audit.md) (`Cerrada`), [SPEC-001-base-architecture-greybox.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/specs/SPEC-001-base-architecture-greybox.md) (`Cerrada`), [SPEC-002-combat-obstacles-mutants.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/specs/SPEC-002-combat-obstacles-mutants.md) (`Cerrada`), [SPEC-003-powerups-weapons-gamefeel.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/specs/SPEC-003-powerups-weapons-gamefeel.md) (`Cerrada`), [GDD_Reference.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/reference/GDD_Reference.md), [ADR-001-arcade-vehicle-and-corner-system.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/adr/ADR-001-arcade-vehicle-and-corner-system.md)

---

## Parte A — SPECIFY

### 1. Objetivo
Transformar el prototipo funcional de `SPEC-001..003` en el **bucle completo de juego offline**, eliminando por completo toda moneda premium (`HC`), compras in-app (`IAP`), `GWallet`, rangos VIP y paquetes monetizados del APK original, e incorporando:
- **Persistencia local segura (`SaveManager`):** guardado atómico en JSON con migración de esquema e integridad ante corrupción.
- **Economía 100% offline (`SC` + `Estrellas`):** precios reconvertidos y curva justa para desbloquear los 8 vehículos, mejorar individualmente los 6 árboles de armas/*power-ups* (`Lv1..6`) y adquirir consumibles.
- **Sistema de Misiones (`MissionManager`):** objetivos dinámicos de carrera única y acumulativos conectados a `EventBus` que otorgan `SC` y `Estrellas`.
- **Flujo completo de pantallas y UI responsiva (16:9, 20:9, 21:9 + *Safe Areas*):** Menú Principal, Garaje (`Vehicles` / `Upgrades` / `Items`), Misiones, Ajustes (modo de control, sensibilidad/inversión/calibración de inclinación, volumen/mute, háptica y toggle *Debug Overlay*), HUD de carrera limpio, Pausa, *Revive* (9 s) y Pantalla de Resultados.

### 2. Alcance

#### Incluido en `SPEC-004`
- Tablas *data-driven* en `src/mutant-roadkill-remaster/data/`:
  - `economy.json`: costos offline (en `SC` y `Estrellas`) de los 8 vehículos, los niveles `2..6` de los 6 árboles globales (`Driver Weapon`, `Roof Turret`, `Nitro`, `Shock`, `Coin Bag`, `Repair Kit`), los 6 ítems/consumibles (`Super Bomb ×5`, `Headstart`, `Super Headstart`, `Revive ×3`, `Bounty Hunter`, `Coin Doubler`) y escalado de *Revive* por `SC` (`100 / 250 / 1,000 SC`).
  - `missions.json`: catálogo mínimo de 24 misiones *data-driven* (de carrera única y acumulativas inspiradas en `TaskFeaturedDataList` / `TaskDataList` / `TaskPurchaseDataList` de `GDD_Reference.md`), con recompensas en `SC` y `Estrellas`.
- **`SaveManager` (Autoload):**
  - Persiste perfil en `user://save_profile.json` usando escritura atómica (`.tmp` → respaldo `.bak` → reemplazo), `schema_version = 1`, *hash* de verificación simple y ruta configurable en pruebas automatizadas (`override_save_path`).
  - Almacena: `sc`, `stars`, `best_distance_meters`, `total_kills`, `total_runs`, `equipped_vehicle_id`, `unlocked_vehicles`, mapa de niveles individuales (`1..6`) por cada árbol de mejora, inventario de consumibles (`super_bomb`, `headstart`, `super_headstart`, `revive`, `bounty_hunter`, `coin_doubler`), estado de las 3 misiones activas e historial completado, y preferencias (`control_mode`, `tilt_sensitivity`, `tilt_invert`, `tilt_neutral_offset`, `sfx_volume`, `sfx_muted`, `haptics_enabled`, `debug_overlay_enabled`).
- **`MissionManager` (Autoload):**
  - Mantiene **3 ranuras de misión activas** sin duplicados y reemplaza automáticamente las completadas con la siguiente misión elegible sin repetir hasta agotar ciclo.
  - Escucha `EventBus` (`run_started`, `run_distance_updated`, `enemy_killed`, `corner_turn_executed`, `perfect_action_triggered`, `powerup_activated`, `super_bomb_triggered`, `player_crashed`, `shop_purchase_completed`, `run_ended`) para evaluar objetivos sin *polling* costoso.
- **Integración del perfil real en gameplay (`PowerUpManager`, `WeaponSystem`, `CombatManager`, `CarController`, `InputManager`, `AudioManager`, `HapticsManager`):**
  - Reemplaza el nivel único simulado de `SPEC-003` por el nivel individual guardado de cada árbol (`in_car_weapon`, `on_car_weapon`, `nitro_box`, `shock`, `money_bag`, `repair_kit`).
  - Integra `Coin Doubler` (`2× SC` permanente) y `Bounty Hunter` (`3× SC` en carrera activable/equipable), `Headstart` (`1.5 mi`) / `Super Headstart` (`3.0 mi` con avance invulnerable rápido `~300 m/s` seguro en rectas/curvas asistidas) e inventario real de `Super Bomb [B]` y `Revive`.
- **UI Responsiva completa (sin reutilizar ventanas debug como UI principal):**
  - `MainMenu`: vista de coche equipado en el escenario 3D de fondo, balance `SC` / `Estrellas` / Récord, botones `PLAY`, `GARAGE`, `MISSIONS`, `SETTINGS` y selector rápido de consumibles previos/durante inicio (`Bounty Hunter`).
  - `GarageMenu`: 3 pestañas (`Vehicles`, `Upgrades`, `Items`), tarjetas con barras `Speed` / `Handling` / `Armor`, pasiva `Camaro 1.5×`, requisitos de `Estrellas` + `SC` y compra/equipado inmediato con guardado atómico.
  - `MissionsOverlay`: las 3 misiones activas con barra de progreso y recompensa (`SC` + `Estrellas`), accesible desde Menú Principal y Pausa.
  - `SettingsMenu`: modo de control (`Tilt`, `Touch Buttons`, `Keyboard`), slider de sensibilidad de inclinación (`0.5..2.0`), *checkbox* `Invert Tilt`, botón `Calibrate Tilt`, volumen/mute de audio, toggle de háptica y toggle de `Debug Overlay`.
  - `GameplayHUD`: interfaz de juego limpia y adaptable a pantallas 20:9 / 21:9 con *Safe Areas*: HP (bloques de armadura), medidor de energía circular/barra + aviso de ruleta, distancia (`m` / `mi`), `SC`, racha *combo*, arma/munición y barra de tiempo `Nitro`/`Shock`, alertas `SWIPE` / `PERFECT`, botón `Super Bomb [B]`, botón temporal `Headstart` (primeros segundos si hay cargas), controles táctiles `<`/`>` en modo táctil y botón `Pause [ESC]`.
  - `PauseOverlay`: `Resume`, `Missions`, `Settings`, `Restart`, `Main Menu` (`get_tree().paused = true`).
  - `ReviveOverlay`: cuenta regresiva de `9 s`, botón `Revive` usando 1 ítem `Revive` o costo escalonado en `SC` (`100 / 250 / 1,000 SC`), limpiando mutantes cercanos al revivir, o `Skip` hacia Resultados.
  - `ResultOverlay`: reemplaza al `GameOverOverlay` temporal; muestra causa de muerte, distancia vs récord (`NEW BEST!`), mutantes eliminados, combo máximo, `SC` ganados (con desglose `2×`/`3×`), progreso de misiones y botones `Play Again`, `Garage` y `Main Menu`.
  - `DebugHUD` se conserva opcional detrás del toggle `debug_overlay_enabled` (`[F3]` o en Ajustes) para diagnóstico y desarrollo.

#### Excluido explícitamente (reservado a `SPEC-005`)
- Sustitución de cajas/primitivas *greybox* por modelos 3D, texturas PBR y escenarios artísticos remasterizados.
- Shaders móviles definitivos, efectos de postproceso finales y reemplazo de SFX PCM por pistas/clips finales `.ogg`/`.wav`.
- Exportación y pruebas de rendimiento/temperatura en dispositivo físico Android `arm64-v8a` vía ADB (`SPEC-005`).

---

### 3. Requisitos Funcionales

- **RF-01 — Economía Offline *Data-Driven* (`economy.json` + `missions.json` + `DataManager`):**
  - `DataManager` carga y valida `economy.json` y `missions.json` en `reload_all()`, garantizando que **ningún** vehículo, mejora o ítem dependa de moneda premium (`HC`).
  - Expone getters tipados para costos de vehículos, niveles de mejora, consumibles, precios de *Revive* y definiciones de misiones.

- **RF-02 — Persistencia Atómica y Segura (`SaveManager`):**
  - Carga `user://save_profile.json` al iniciar. Si no existe, crea perfil limpio con `car01` desbloqueado, niveles `1` en los 6 árboles, `sc = 0`, `stars = 0` y 3 misiones iniciales.
  - Si el archivo principal está corrupto o falla validación de esquema/*checksum*, intenta restaurar `.bak` antes de regenerar valores por defecto sin crashear.
  - Toda transacción (`spend_sc`, `add_rewards`, `buy_vehicle`, `buy_upgrade`, `buy_item`, `consume_item`, `set_setting`) persiste de forma atómica y emite `EventBus.profile_updated`.

- **RF-03 — Misiones Dinámicas (`MissionManager`):**
  - Soporta criterios de **carrera única** (`run_distance`, `run_kills`, `run_perfect_drifts`, `run_near_misses`, `run_break_attacks`, `run_scrapes`) y **acumulativos** (`total_distance`, `total_kills`, `total_scrapes`, `total_super_bombs`, `total_upgrades_bought`, `total_vehicles_owned`).
  - Al cumplirse el objetivo en plena carrera o en el garaje, acredita `reward_sc` y `reward_stars` en `SaveManager`, emite `EventBus.mission_completed(mission_id, title, reward_sc, reward_stars)` y rota la ranura a una nueva misión al terminar/reclamar.

- **RF-04 — Garaje y Compras (`GarageMenu`):**
  - `Vehicles`: verifica `stars >= req_stars` y `sc >= cost_sc`. Si cumple, descuenta `sc`, desbloquea y equipa el vehículo (`save_mgr.equip_vehicle(id)`).
  - `Upgrades`: muestra nivel actual (`Lv1..6`), estadísticas actuales vs siguiente nivel y costo del siguiente nivel (`cost_sc`). Al comprar, incrementa el árbol específico en `SaveManager`.
  - `Items`: permite comprar packs consumibles (`Super Bomb ×5`, `Headstart`, `Super Headstart`, `Revive ×3`, `Bounty Hunter`) acumulables en inventario, y `Coin Doubler (2×)` como compra única permanente (`owned`).

- **RF-05 — Integración Real de Mejoras y Consumibles en Carrera:**
  - Al iniciar carrera (`MainController` / `GreyboxMain`), `PowerUpManager` lee cada árbol independientemente desde `SaveManager` (`get_upgrade_level(tree_id)`), manteniendo opcional el override `[U]` solo si el modo debug está activo.
  - `CombatManager` aplica multiplicador efectivo de `SC`: `×1` base, `×2` con `Coin Doubler`, `×3` con `Bounty Hunter` activado en carrera (no apilable de forma desproporcionada o aplicando el mayor/multiplicativo definido en `economy.json`).
  - `Headstart` (`1.5 mi` ≈ `2,414 m`) y `Super Headstart` (`3.0 mi` ≈ `4,828 m`) activan un desplazamiento rápido invulnerable (`headstart_speed = 260–300 m/s`) con giro automático en curvas hasta completar la distancia del impulso, aterrizando con transición limpia de cámara y `0` daño.

- **RF-06 — Flujo de Pantallas y Estado de Juego (`ScreenRouter` / `GreyboxMain`):**
  - Separa explícitamente los estados `MENU`, `PLAYING`, `PAUSED`, `REVIVE_PROMPT` y `RESULTS`:
    - En `MENU`, el coche recorre suavemente un tramo demostrativo o permanece en vista previa con el HUD de juego oculto y `CarController` sin colisiones mortales.
    - Al pulsar `PLAY`, inicia la carrera en pista limpia (`restart_run()`), muestra `GameplayHUD` y oculta menús.
    - En `PAUSED`, `get_tree().paused = true` congela simulación y temporizadores hasta `Resume`, `Restart` o `Main Menu`.

- **RF-07 — Flujo de *Revive* (`ReviveOverlay`) y Resultados (`ResultOverlay`):**
  - Tras morir (`player_crashed`) y pasar la pausa dramática (`0.6 s`), en lugar de cerrar directamente la carrera, si `revive_used_count < max_revives_per_run` (3) muestra `ReviveOverlay` con contador `9.0 s`.
  - Si el jugador elige revivir (consumiendo 1 ítem `Revive` o pagando `100 / 250 / 1,000 SC`), restaura `current_hp = max_hp`, limpia mutantes colgados/cercanos y obstáculos en `60 m` (invulnerabilidad breve `2.5 s` de reincorporación), y reanuda la carrera conservando distancia, combo/kills y `SC`.
  - Al cancelar, expirar los `9 s`, o agotar revives, cierra la carrera, acredita `SC` finales en `SaveManager` (actualizando `best_distance_meters`) y muestra `ResultOverlay`.

- **RF-08 — Ajustes Conectados (`SettingsMenu`):**
  - Cambios en `Tilt Sensitivity`, `Invert Tilt`, `Control Mode`, `Calibrate Tilt`, `SFX Volume` / `Mute`, `Haptics` y `Debug Overlay` se aplican en tiempo real sobre `InputManager`, `AudioManager`, `HapticsManager` y `DebugHUD`, persistiendo en `SaveManager`.

- **RF-09 — UI Responsiva 20:9 / 21:9 + *Safe Areas*:**
  - Todas las vistas nuevas usan contenedores `MarginContainer` + `SafeArea` calculada con `DisplayServer.get_display_safe_area()` (con fallback seguro en *headless* y escritorio) y anclajes fluidos probables tanto en `1280×720` (`16:9`) como en `2400×1080` (`20:9`) y `2520×1080` (`21:9`).

---

### 4. Requisitos No Funcionales
- **RNF-01 — Zero GC Spikes en Carrera:** Mantener `PoolManager.runtime_allocations == 0` durante carreras completas (incluyendo `Headstart`, `Revive` y `ResultOverlay` + múltiples reinicios).
- **RNF-02 — Tipado Estricto y Autoloads sin `class_name`:** Todos los scripts siguen tipado estático estricto; `SaveManager` y `MissionManager` siguen la convención de Autoload sin `class_name`.
- **RNF-03 — Persistencia Offline Resiliente:** Ninguna operación de disco falla si falta el archivo o está dañado; los tests automatizados usan siempre rutas de perfil temporales aisladas.
- **RNF-04 — Compatibilidad Total con Regresiones:** `verify_spec001.gd`, `verify_spec002.gd` y `verify_spec003.gd` continúan ejecutándose y pasando al 100%.

---

### 5. Casos Borde (`CB`)
- **CB-01 — Perfil corrupto o inexistente:** `user://save_profile.json` con JSON inválido restaura `.bak` si es válido o crea perfil limpio de fábrica sin excepciones.
- **CB-02 — Compra inválida o doble clic:** Intentar comprar vehículo sin Estrellas o sin `SC` suficientes, subir un árbol ya en `Lv6`, o recomprar `Coin Doubler` ya adquirido retorna `false` sin modificar saldo.
- **CB-03 — *Revive* tras `ByCorner` o `ByJumper`:** Revivir tras fallar una curva (`ByCorner`) o volcar (`ByJumper`) reposiciona el vehículo centrado en la calzada (`lateral_offset = 0`, `mutant_tip_roll_deg = 0`), limpia slots/obstáculos próximos y reanuda seguro sin morir en el mismo frame.
- **CB-04 — *Headstart* cruzando intersecciones de 90°:** Durante `Headstart`/`Super Headstart`, el coche ejecuta automáticamente las curvas de 90° sin exigir *swipe* manual para completar `1.5` / `3.0` millas de forma segura.
- **CB-05 — Pausar y reiniciar o volver al menú:** Salir de `PauseOverlay` hacia `Restart` o `Main Menu` siempre restaura `get_tree().paused = false` antes de reiniciar el mundo y reciclar todos los pools.
- **CB-06 — `GameplayHUD` limpio vs `DebugHUD`:** Con `debug_overlay_enabled = false`, `DebugHUD` permanece oculto sin consumir espacio visual, pudiendo alternarse con `[F3]` o desde `SettingsMenu`.

---

### 6. Criterios de Aceptación Verificables (`CA`)
- **`CA-01` (Tablas JSON Economía y Misiones):** `DataManager` valida `economy.json` (8 vehículos, 6 árboles × niveles 2–6, 6 ítems) y `missions.json` (`>= 24` misiones) con precios 100% libres de `HC`.
- **`CA-02` (`SaveManager` Atómico y Resiliente):** Guarda y recarga `SC`, Estrellas, vehículos, niveles independientes por árbol, inventario y preferencias; recupera limpiamente ante archivo corrupto.
- **`CA-03` (Garaje: Vehículos, Mejoras por Árbol e Ítems):** Valida requisitos de Estrellas + `SC`, rechaza fondos insuficientes (`CB-02`), sube individualmente cada árbol (`Lv1→Lv6`) y refleja el nivel real en `WeaponSystem`/`PowerUpManager`.
- **`CA-04` (`MissionManager` Dinámico):** Completa misiones de carrera única y acumulativas vía `EventBus`, acredita `SC` + `Estrellas` en `SaveManager` y rota automáticamente a nuevas misiones sin duplicados.
- **`CA-05` (*Coin Doubler* + *Bounty Hunter* + `Headstart`):** `Coin Doubler` y `Bounty Hunter` multiplican monedas de carrera correctamente; `Headstart` recorre `>= 2,400 m` invulnerable con giro automático en curvas sin errores ni asignaciones.
- **`CA-06` (*Revive* 9 s y Resultados):** Al morir con saldo/ítem disponible muestra `ReviveOverlay`; al revivir restaura `HP`, limpia amenaza inmediata, conserva distancia/`SC` y continúa corriendo; al finalizar acredita ganancias en `SaveManager` y muestra `ResultOverlay`.
- **`CA-07` (`SettingsMenu` Persistente):** Modificar sensibilidad/inversión de inclinación, modo de control y volumen/mute actualiza inmediatamente `InputManager`/`AudioManager` y sobrevive a recarga de `SaveManager`.
- **`CA-08` (Flujo UI Completo + Responsividad `20:9` / `21:9`):** Transiciones `MainMenu → Garage → Play → Pause → Revive → Result → MainMenu` sin errores ni fugas, manteniendo layouts válidos en `1280×720` y `2520×1080`.
- **`CA-09` (*Zero-GC* Integral):** `PoolManager.runtime_allocations == 0` durante carrera con `Headstart`, `Revive` y `5` transiciones/reinicios entre Menú y Gameplay.
- **`CA-10` (No Regresión):** `verify_spec001.gd`, `verify_spec002.gd` y `verify_spec003.gd` siguen pasando al 100%.

---

## Parte B — PLAN

### 1. Economía Offline Propuesta (`economy.json` — Sin `HC`, IAP ni VIP)
Conversión directa desde `GDD_Reference.md` sustituyendo `HC` por `SC` + `Estrellas` alcanzables en partidas normales:

| Categoría | Ítem / Nivel | Requisito Estrellas | Costo Propuesto Offline (`SC`) | Notas |
|---|---|---:|---:|---|
| **Vehículos (8)** | `car01` (Old Muscle) | 0 | Gratis | Vehículo inicial |
| | `car02` (Old SUV) | 5 | `2,000 SC` | |
| | `Pickup` (Old Truck) | 12 | `6,500 SC` | |
| | `jeep` (Jeep) | 20 | `14,000 SC` | *(Original 200 HC → SC)* |
| | `car03` (Hummer) | 30 | `30,000 SC` | |
| | `SUV_black` (Black SUV) | 42 | `55,000 SC` | *(Original 600 HC → SC)* |
| | `car_camaro` (Camaro) | 50 | `90,000 SC` | Pasiva `FastMeter 1.5×` |
| | `car_prime` (Prime) | 65 | `130,000 SC` | Armadura `6 HP` *(Original 800 HC → SC)* |
| **Árboles Armas (`InCar`/`OnCar`)** | Lv2 / Lv3 / Lv4 / Lv5 / Lv6 | — | `400 / 1,000 / 3,500 / 9,000 / 18,000 SC` | Por cada árbol individual |
| **Árboles `Nitrogen` / `Shock`** | Lv2 / Lv3 / Lv4 / Lv5 / Lv6 | — | `300 / 800 / 3,000 / 8,000 / 16,000 SC` | Por cada árbol individual |
| **Árboles `Coin Bag` / `Repair Kit`** | Lv2 / Lv3 / Lv4 / Lv5 / Lv6 | — | `800 / 2,000 / 4,500 / 8,500 / 15,000 SC` | *(Original Lv2–6 HC → SC)* |
| **Consumibles e Ítems** | `Super Bomb ×5` | — | `1,200 SC` | Uso manual `[B]` / HUD |
| | `Headstart (1.5 mi)` ×1 | — | `1,000 SC` | Arranque rápido invulnerable |
| | `Super Headstart (3.0 mi)` ×1 | — | `2,500 SC` | |
| | `Revive ×3` | — | `2,200 SC` | Alternativa sin ítem: `100 / 250 / 1,000 SC` |
| | `Bounty Hunter (3× SC)` ×1 | — | `1,500 SC` | Dura 1 carrera |
| | `Coin Doubler (2× SC)` | — | `35,000 SC` | Desbloqueo único permanente |

### 2. Arquitectura y Mapa de Archivos (`SPEC-004`)
```text
src/mutant-roadkill-remaster/
├── project.godot                       [EXTENDER: Autoloads SaveManager y MissionManager; acción debug_toggle_hud [F3]]
├── core/
│   ├── event_bus.gd                    [EXTENDER: señales profile_updated, mission_updated, mission_completed, shop_purchase_completed, revive_requested]
│   ├── data_manager.gd                 [EXTENDER: carga y getters de economy.json y missions.json]
│   ├── input_manager.gd                [EXTENDER: getters/setters públicos de sensibilidad, inversión y offset para SettingsMenu]
│   ├── audio_manager.gd                [EXTENDER: volumen maestro dB y sincronización con SaveManager]
│   ├── save_manager.gd                 [NUEVO Autoload: guardado JSON atómico, migración, saldo, niveles, inventario y ajustes]
│   └── mission_manager.gd              [NUEVO Autoload: 3 misiones activas, tracking vía EventBus y recompensas]
├── data/
│   ├── economy.json                    [NUEVO: tabla offline vehículos/mejoras/ítems/revive]
│   └── missions.json                   [NUEVO: catálogo >= 24 misiones carrera única y acumulativas]
├── gameplay/
│   ├── vehicle/car_controller.gd       [EXTENDER: soporte Headstart invulnerable + assisted turns + revive_cleanup]
│   ├── combat/combat_manager.gd        [EXTENDER: multiplicadores 2x/3x SC y flujo Revive vs GameOver definitivo]
│   ├── powerups/powerup_manager.gd     [EXTENDER: niveles individuales por árbol desde SaveManager + inventario SuperBomb]
│   ├── greybox_main.gd / .tscn         [EXTENDER: estados MENU/PLAYING/PAUSED/REVIVE/RESULTS e integración pantallas UI]
└── ui/
    ├── main_menu.gd / .tscn            [NUEVO: pantalla principal sobre vista 3D]
    ├── garage_menu.gd / .tscn          [NUEVO: pestañas Vehicles / Upgrades / Items]
    ├── missions_overlay.gd / .tscn     [NUEVO: visor 3 misiones activas]
    ├── settings_menu.gd / .tscn        [NUEVO: Tilt/Controls, Calibración, Audio, Haptics, Debug toggle]
    ├── gameplay_hud.gd / .tscn         [NUEVO: HUD limpio responsivo 16:9..21:9 + Safe Areas]
    ├── pause_overlay.gd / .tscn        [NUEVO: menú pausa]
    ├── revive_overlay.gd / .tscn       [NUEVO: cuenta atrás 9s ítem/SC]
    ├── result_overlay.gd / .tscn       [NUEVO: resumen final, récords y misiones]
    └── debug_hud.gd / .tscn            [EXTENDER: ocultable con F3 / toggle ajustes; keep compatibilidad tests]
```

### 3. Decisiones Pendientes de Confirmación antes de Implementar
Antes de escribir el código de `SPEC-004`, confírmame estas **3 decisiones**:

1. **Requisitos de Estrellas para desbloquear vehículos (en modo Offline):**
   - **Opción A (Recomendada — Estrellas reescaladas + SC):** Mantener la progresión por Estrellas de misiones con umbrales reescalados a partidas offline (`0 / 5 / 12 / 20 / 30 / 42 / 50 / 65 Estrellas` como en la tabla propuesta), dando sentido real al sistema de misiones sin volverse interminable (como las `1,000` estrellas del F2P original).
   - **Opción B (Solo `SC`, sin candado de Estrellas):** Permitir comprar cualquier vehículo en cuanto se reúna su precio en `SC` (dejando las misiones solo como fuente extra de `SC`).

2. **Pantalla de *Revive* (9 s) al morir:**
   - **Opción A (Recomendada — Fiel al flujo del APK):** Mostrar `ReviveOverlay` con cuenta atrás de `9 s` (solo si queda algún revive disponible en la carrera, máx. 3 por run, pagando con ítem `Revive` o `100 / 250 / 1,000 SC`) con botón rápido `Skip` para pasar de inmediato a Resultados.
   - **Opción B (Sin *Revive*, directo a Resultados):** Ir siempre directo a `ResultOverlay` al morir, como en `GameOverOverlay` de `SPEC-002`.

3. **Visibilidad del `GameplayHUD` limpio vs `DebugHUD` al iniciar:**
   - **Opción A (Recomendada):** Al entrar en `PLAY`, mostrar el nuevo **`GameplayHUD` limpio y responsivo** (armadura, energía, distancia, `SC`, combo, arma/powerup activo, `Super Bomb`, `Headstart`, `Pause`), y ocultar `DebugHUD` por defecto (activable en cualquier momento desde `SettingsMenu` o pulsando `[F3]`).
   - **Opción B:** Mantener `DebugHUD` visible también por defecto encima del `GameplayHUD` hasta `SPEC-005`.

---

## Parte C — TASKS (Ordenadas por Dependencias)

1. **`T-01` — Tablas `economy.json`, `missions.json` y `DataManager`:** crear ambos archivos JSON offline y extender `core/data_manager.gd` con validación y getters tipados.
2. **`T-02` — Señales `EventBus`, `InputManager` (`[F3]`) y `AudioManager`:** extender señales económicas/UI/misiones y añadir control de volumen maestro + sensibilidad/offset configurables.
3. **`T-03` — `SaveManager` (Autoload):** implementar persistencia JSON atómica (`.tmp` + `.bak`), migración de esquema, validación de integridad y API completa de saldo, vehículos, árboles de mejora, inventario y ajustes.
4. **`T-04` — `MissionManager` (Autoload):** implementar rotación de 3 misiones activas, seguimiento en tiempo real por `EventBus` y acreditación automática de `SC` + `Estrellas`.
5. **`T-05` — Integración de Economía/Consumibles en Gameplay:** conectar niveles individuales por árbol en `PowerUpManager`/`WeaponSystem`, multiplicadores `2×`/`3×` en `CombatManager`, `Headstart`/`Super Headstart` en `CarController`, y flujo de `Revive` con limpieza segura del entorno.
6. **`T-06` — `GameplayHUD` Responsivo (*Safe Areas* 20:9 / 21:9):** crear escena y script del HUD limpio de carrera con controles táctiles, barras de HP/energía/powerups y botones `Super Bomb` / `Headstart` / `Pause`.
7. **`T-07` — `MainMenu`, `PauseOverlay`, `ReviveOverlay` y `ResultOverlay`:** crear todas las pantallas del bucle principal con navegación limpia y acreditación final de carrera.
8. **`T-08` — `GarageMenu` (`Vehicles` / `Upgrades` / `Items`):** implementar tarjetas de los 8 vehículos con barras, compra/equipado de los 6 árboles individuales y tienda de consumibles.
9. **`T-09` — `MissionsOverlay` y `SettingsMenu`:** implementar visor de misiones activas y pantalla de ajustes conectada en tiempo real a `InputManager`, `AudioManager`, `HapticsManager` y `DebugHUD`.
10. **`T-10` — Router e Integración en `GreyboxMain`:** añadir estados (`MENU`/`PLAYING`/`PAUSED`/`REVIVE`/`RESULTS`), escenario vivo de fondo para el menú principal y soporte toggle `[F3]` de `DebugHUD` sin romper los tests de `SPEC-001..003`.
11. **`T-11` — Verificación Automática (`tools/verify_spec004.gd`):** implementar y ejecutar pruebas *headless* cubriendo `CA-01`..`CA-10` (usando perfil temporal aislado y comprobando `runtime_allocations == 0`) además de re-ejecutar `verify_spec001.gd`, `verify_spec002.gd` y `verify_spec003.gd`.
12. **`T-12` — Cierre Documental y Prueba Interactiva:** actualizar checkboxes y estado en `SPEC-004` y presentar controles/pantallas para prueba interactiva en Godot (`F5`).

---

## Parte D — VERIFY (Protocolo de Validación)

1. `HOME=/tmp/godot_verify godot --headless --path src/mutant-roadkill-remaster --import --quit` (0 errores, 0 warnings).
2. `HOME=/tmp/godot_verify godot --headless --path src/mutant-roadkill-remaster -s ../../tools/verify_spec001.gd` (`ALL CHECKS PASSED`).
3. `HOME=/tmp/godot_verify godot --headless --path src/mutant-roadkill-remaster -s ../../tools/verify_spec002.gd` (`ALL CHECKS PASSED`).
4. `HOME=/tmp/godot_verify godot --headless --path src/mutant-roadkill-remaster -s ../../tools/verify_spec003.gd` (`ALL CHECKS PASSED`).
5. `HOME=/tmp/godot_verify godot --headless --path src/mutant-roadkill-remaster -s ../../tools/verify_spec004.gd` (`CA-01`..`CA-10` 100% PASS, `runtime_allocations == 0`).
6. Prueba interactiva en Godot (`F5`) recorriendo Menú Principal → Garaje → Ajustes → Misiones → Partida con `Headstart` → Pausa → `Revive` → Resultados.
