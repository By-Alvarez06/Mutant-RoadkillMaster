# SPEC-005 — Remaster Visual, Optimización Móvil y Exportación Android (`arm64-v8a`)

- **ID:** `SPEC-005`
- **Título:** Remaster Visual, Optimización Móvil y Exportación Android (`arm64-v8a`)
- **Estado:** `Borrador / Pendiente de Aprobación`
- **Metodología:** Spec-Driven Development (SDD) — *Specify → Plan → Tasks → Implement → Verify* (`Context.md`)
- **Dependencias:** [SPEC-000-apk-audit.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/specs/SPEC-000-apk-audit.md) (`Cerrada`), [SPEC-001-base-architecture-greybox.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/specs/SPEC-001-base-architecture-greybox.md) (`Cerrada`), [SPEC-002-combat-obstacles-mutants.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/specs/SPEC-002-combat-obstacles-mutants.md) (`Cerrada`), [SPEC-003-powerups-weapons-gamefeel.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/specs/SPEC-003-powerups-weapons-gamefeel.md) (`Cerrada`), [SPEC-004-offline-economy-garage-ui.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/specs/SPEC-004-offline-economy-garage-ui.md) (`Cerrada`), [GDD_Reference.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/reference/GDD_Reference.md), [ADR-001-arcade-vehicle-and-corner-system.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/adr/ADR-001-arcade-vehicle-and-corner-system.md)

---

## Parte A — SPECIFY

### 1. Objetivo
Sustituir el acabado *greybox* actual del proyecto por un **remaster visual estilizado *Clean-Room*** diseñado específicamente para rendimiento móvil sostenido (**60 FPS objetivo** en Vulkan *Mobile* para Android `arm64-v8a`), consolidar la identidad postapocalíptica de la interfaz y audio, e implementar la cadena reproducible de **exportación APK `arm64-v8a` + verificación vía ADB** sin romper ninguna mecánica ni regla de *Zero-GC* validada en `SPEC-001`..`SPEC-004`.

### 2. Alcance

#### Incluido en `SPEC-005`
1. **Datos de Configuración Visual y Calidad (`visual_config.json` + `DataManager`):**
   - Definir paletas e interpolación atmosférica de biomas (`City` urbano nublado/asfalto agrietado vs `Desert` atardecer ocre/arena cálida), perfiles visuales por vehículo (`car01`, `car02`, `Pickup`, `jeep`, `car03`, `SUV_black`, `car_camaro`, `car_prime`), umbrales de humo por daño (`CarBrokenSmokeData`: 3 niveles al `<= 66%`, `<= 33%` y `1 HP`) y presets gráficos móviles (`low`, `medium`, `high`).
2. **Shaders Móviles Ligeros y Biblioteca de Materiales Compartidos:**
   - Shaders GLSL propios (`assets/shaders/`) optimizados para GPU móvil (`render_mode unshaded` o `diffuse_lambert` / PBR simplificado sin pases costosos):
     - `road_asphalt.gdshader`: calzada con textura procedural de asfalto, grietas, marcas de rodadura, líneas viales discontinuas y mezcla de polvo según bioma.
     - `building_facade.gdshader`: fachadas urbanas en ruinas con patrones de ventanas oscuras/iluminadas y desgaste de concreto sin texturas externas pesadas.
     - `desert_terrain.gdshader`: terreno y dunas desérticas con variación cromática y polvo.
     - `energy_pulse.gdshader`: aura de `Shock`, llama/escape de `Nitro` y brillo de coleccionables/halos `_R`.
   - `MaterialLibrary` / recursos `.tres` compartidos para minimizar cambios de estado y *draw calls* sin instanciar materiales por entidad en tiempo de ejecución.
3. **Remaster Geométrico 3D *Clean-Room* (preservando hitboxes y *Object Pooling*):**
   - **8 Vehículos diferenciados (`car_controller.tscn` + `CarVisualBuilder`):** conservar intactos `CollisionShape3D` (`2.4 × 5.15 m`), `MonsterSlotLF/LB/RF/RB` y pivotes físicos; reconstruir `VisualRoot` con siluetas compuestas propias por clase (muscle car, SUV, pickup con platón, jeep abierto con barra antivuelco, hummer ancho, SUV táctico negro, camaro deportivo con franjas de carreras, camión pesado *Prime* con parachoques reforzado), faros frontales emisivos, luces de freno, parabrisas reflectivo, ruedas con llanta/rin que giran proporcionalmente a la velocidad y ángulo de dirección, torreta modular que escala visualmente según nivel (`Lv1..Lv6`), escapes dobles con llama de `Nitro`, escudo/arcos de `Shock` y sistema de **3 niveles de humo de daño** (`CarBrokenSmokeData`) integrado con `VfxPool`.
   - **Los 7 chunks de pista (`chunk_straight_city/desert`, `chunk_transition_*`, `chunk_corner_left/right/t`):** reemplazar bloques planos por asfalto detallado, aceras/guardarraíles industriales con postes, fachadas variadas con ventanas, farolas/postes con focos emisivos en Ciudad, dunas/rocas/carteles oxidados en Desierto y chevrones luminosos direccionales en las intersecciones de 90° (`CornerTrigger`).
   - **Controlador Atmosférico (`EnvironmentController`):** transición suave de color de cielo (`ProceduralSkyMaterial`), luz direccional y niebla lineal (`200–350 m`) al cruzar entre `City` y `Desert`.
   - **Los 4 obstáculos (`obs_wrecked_car`, `obs_wrecked_truck`, `obs_concrete_barrier`, `obs_road_barricade`):** mejorar acabado metálico/oxidado, cristales rotos y franjas de peligro manteniendo exactamente las cajas de colisión de `obstacles.json`.
   - **Mutantes (`mutant.tscn` + `mutant.gd`):** silueta estilizada articulada (torso, cabeza, brazos, piernas) con distinción visual clara sin depender de cajas primitivas:
     - *Jumper* (`Wander`, `Lucky`, `Jumper_lv1..3`): postura encorvada ágil; `LuckyMutant` con brillo dorado distintivo.
     - *Claw / ThickArmor* (`BigMutant_lv1..3`): torso robusto, hombreras acorazadas y garras rojas/metálicas sobredimensionadas.
     - *Bomber* (`BombMutant_lv1..3`, `BigBombMutant_lv1`): bidón explosivo en espalda/pecho con pulso luminoso de advertencia.
     - *Variantes Regenerativas (`_R`)*: venas/halo bio-luminiscente cian.
     - Animación procedural ligera *Zero-GC* (balanceo de carrera, agarre al vehículo y golpe) y uso de materiales compartidos pre-cacheados (eliminando `duplicate()` por spawn).
     - `TypeTag` oculto por defecto en partida normal y visible automáticamente al activar `[F3]` / *Debug Overlay* (sujeto a confirmación del usuario).
   - **Coleccionables y VFX (`collectible_pickup.tscn`, `vfx_effect.tscn`, `vfx_pool.gd`):** siluetas legibles por tipo (batería eléctrica para `Shock`, cilindro de `Nitro`, bolsa de monedas, caja cruz verde para `RepairKit`, torreta/munición para armas) y estelas/chispas de raspado, impactos y explosiones usando exclusivamente el pool precalentado (`vfx_pool_size = 64`).
4. **Tema UI Postapocalíptico y Limpieza (`assets/themes/wasteland_theme.tres`):**
   - Unificar tipografía/estilos (botones metálicos con borde industrial ámbar/óxido, paneles oscuros translúcidos con contraste alto y estados *hover*/*pressed*/*focus*) en las 8 pantallas existentes: `MainMenu`, `GarageMenu`, `MissionsOverlay`, `SettingsMenu`, `GameplayHUD`, `PauseOverlay`, `ReviveOverlay` y `ResultOverlay`.
   - Eliminar el legado en desuso `ui/game_over_overlay.gd` y `ui/game_over_overlay.tscn` (comprobando `0` referencias activas tras actualización de `greybox_main` si hiciera falta).
   - Ampliar `DebugHUD` con telemetría ligera en tiempo real: `FPS`, tiempo de frame (ms), *draw calls* (`RenderingServer.get_rendering_info`), memoria de vídeo estimada y estado del preset de calidad activa.
5. **Audio Ambiental Reactivo (`AudioManager`):**
   - Conservar los 12 SFX procedurales de `SPEC-003`, añadir SFX de interfaz (clic/compra/error) y sumar capa continua opcional de **motor reactivo** (pitch/volumen modulados por velocidad y `Nitro`) + **loop musical rítmico industrial** sintetizado en PCM 16 bits, con controles de volumen independientes en `SettingsMenu` persistidos en `SaveManager`.
6. **Optimización Móvil y `GraphicsQualityManager`:**
   - Ajustar `project.godot`: desactivar `lights_and_shadows/multi_bounce_occlusion/enabled` (costoso en GPU móvil) y activar `display/window/energy_saving/keep_screen_on=true` (indispensable jugando con acelerómetro/*Tilt*).
   - Aplicar `cast_shadow = SHADOW_CASTING_SETTING_OFF` en proyectiles, VFX, coleccionables y decoración lejana; configurar `visibility_range_end` en props secundarios para recorte temprano.
   - Implementar presets `Low` / `Medium` / `High` seleccionables desde `SettingsMenu` y guardados en `SaveManager` (escala de resolución 3D, calidad/distancia de sombras, partículas de humo/estelas).
7. **Branding, Íconos y Pipeline de Exportación Android (`arm64-v8a`):**
   - Generar íconos originales *Clean-Room* en `assets/icons/`: `icon.svg` renovado, `icon_main_192.png`, `icon_adaptive_fg_432.png`, `icon_adaptive_bg_432.png` y `splash_1080.png`.
   - Corregir `src/mutant-roadkill-remaster/export_presets.cfg`:
     - Cambiar `export_path="./A.apk"` → `"../../builds/mutant-roadkill-remastered-debug.apk"`.
     - Cambiar `package/unique_name="com.example.$genname"` → identificador válido (propuesto `com.remaster.mutantroadkill`, sujeto a confirmación).
     - Establecer `package/name="Mutant Roadkill Remastered"`, `version/code=1`, `version/name="0.5.0"`.
     - Mantener exclusivo `architectures/arm64-v8a=true` (`armeabi-v7a=false`, `x86=false`, `x86_64=false`).
     - Activar `permissions/vibrate=true` (requerido para `HapticsManager` en Android), `screen/immersive_mode=true` y `screen/edge_to_edge=true`.
     - Enlazar `launcher_icons/*` y `splash_screen/icon` a los assets generados.
   - Actualizar `.gitignore` en la raíz del repo para ignorar `builds/`, `*.apk`, `*.aab`, `*.keystore` y `*.jks`.
   - Crear script reproducible `tools/export_android.sh` + lista de verificación ADB (`adb install -r` y `adb logcat -s godot`).

#### Excluido de `SPEC-005`
- Reutilización de modelos `.fbx`, texturas `.png`/`.pvr`, prefabs UI o pistas `.mp3`/`.wav` extraídos de `reference/apk_unpacked/` (prohibido por política *Clean-Room* de `Context.md`).
- Publicación en tiendas (Google Play Console) o almacenamiento de llaves de firma privadas dentro del repositorio.
- Compilación para arquitecturas obsoletas de 32 bits (`armeabi-v7a`) o `x86`.

---

### 3. Requisitos Funcionales y No Funcionales

#### Requisitos Funcionales (`RF`)
- **RF-01 — Diferenciación Visual de los 8 Vehículos:** Cada `vehicle_id` en `vehicles.json` posee geometría compuesta, colores, detalles de carrocería y progresión visual de torreta (`Lv1..Lv6`) cargados al iniciar/equipar desde `GarageMenu` sin alterar los límites de colisión (`2.4 × 5.15 m`) ni los 4 `MonsterSlot*`.
- **RF-02 — Atmósfera Dual y Señalización en Pista:** Los chunks de `City` y `Desert` aplican materiales dedicados y `EnvironmentController` interpola luz, cielo y niebla en las transiciones `city_desert` y `desert_city`. Las intersecciones 90° muestran chevrones direccionales luminosos además del indicador HUD.
- **RF-03 — Humo de Daño (`CarBrokenSmokeData`) y Feedback de Estado:** Al bajar la armadura a `<= 66%` (`Lv1`), `<= 33%` (`Lv2`) o `1 HP` (`Lv3`), el vehículo emite humo progresivo usando `VfxPool` (`Zero-GC`); durante `Nitro` muestra estela/llamas en escapes y durante `Shock` muestra pulso eléctrico visible.
- **RF-04 — Legibilidad Inmediata de Mutantes y Obstáculos:** Cada arquetipo (`Jumper`, `Claw`, `Bomber`, `BigBombMutant`, variantes `_R` y `LuckyMutant`) y cada obstáculo se distinguen inequívocamente por silueta, accesorios y emisión luminosa sin depender de primitivas genéricas; `TypeTag` obedece la configuración de debug.
- **RF-05 — Tema UI Unificado:** Las 8 escenas UI comparten `wasteland_theme.tres` manteniendo legibilidad, *Safe Areas* (`20:9` / `21:9`) y jerarquía táctil para pantallas móviles (`>= 48 dp` equivalentes en botones principales).
- **RF-06 — Presets Gráficos en Vivo (`GraphicsQualityManager`):** `SettingsMenu` permite elegir entre `Low`, `Medium` y `High`, aplicando los cambios inmediatamente en GPU y guardándolos en `SaveManager`.
- **RF-07 — Audio Reactivo Motor + Música + UI:** `AudioManager` genera en arranque clips en bucle para motor y música ambiental (sin asignaciones en gameplay), ajustando el tono del motor a la velocidad del vehículo y permitiendo silenciar/regular SFX y música por separado.
- **RF-08 — Exportación Android `arm64-v8a` Reproducible:** `export_presets.cfg` y `tools/export_android.sh` generan un `.apk` instalable y firmado (debug keystore automático o keystore externo por variables de entorno) conteniendo únicamente librería nativa `lib/arm64-v8a/`.

#### Requisitos No Funcionales (`RNF`)
- **RNF-01 — Zero GC Spikes Intacto:** `PoolManager.runtime_allocations == 0` durante carreras completas (incluyendo humo de daño, animaciones procedurales, transiciones de bioma, cambios de vehículo y múltiples reinicios).
- **RNF-02 — Presupuesto Móvil (60 FPS Objetivo):** Reducir cambios de material compartiendo recursos cacheados; limitar sombras activas únicamente a carrocería/obstáculos/mutantes cercanos; sin luces dinámicas `OmniLight3D`/`SpotLight3D` por proyectil o por chunk.
- **RNF-03 — Sin Dependencias Externas No Autorizadas / *Clean-Room*:** 100% de shaders, mallas procedurales, íconos, tema UI y audio generados dentro del repositorio sin copiar archivos de `reference/apk_unpacked/`.
- **RNF-04 — Compatibilidad Total y Cero Regresiones:** `verify_spec001.gd`..`verify_spec004.gd` siguen ejecutándose y pasando al 100% tras completar el remaster.
- **RNF-05 — Tipado Estático Estricto:** Todos los scripts nuevos o modificados mantienen tipado estático estricto de GDScript 4.8 y los Autoloads no usan `class_name`.
- **RNF-06 — Artefactos Fuera de Git:** Ningún `.apk` ni `.keystore` se rastrea en Git.

---

### 4. Casos Borde (`CB`)
- **CB-01 — Cambio de preset gráfico en plena carrera:** Cambiar entre `Low` / `Medium` / `High` desde Pausa → Ajustes reconfigura sombras y escala 3D del viewport al instante sin reiniciar ni desincronizar `CarCamera`.
- **CB-02 — Transición `City ↔ Desert` durante `Headstart` o `Nitro`:** A `70–280 m/s`, `EnvironmentController` no deja colores atascados ni genera saltos bruscos si se cruzan varios chunks en pocos segundos.
- **CB-03 — `Floating Origin` (`500 m`) con VFX de humo/llamas:** El reajuste de origen mundial desplaza correctamente partículas y efectos activos de `VfxPool` sin dejar rastros congelados atrás.
- **CB-04 — `SettingsMenu` en modo *Headless* / PC vs Android:** En *headless* (sin servidor de audio ni ventana gráfica real), `AudioManager` y `GraphicsQualityManager` no generan errores ni fallos de shader/viewport.
- **CB-05 — Permiso de vibración y pantalla encendida en Android:** El manifiesto exportado en el APK incluye `android.permission.VIBRATE` y bandera `keep_screen_on` activa para evitar bloqueo automático al inclinar el teléfono.
- **CB-06 — Exportación sin Gradle / Sin conexión:** `use_gradle_build=false` permite empaquetar directamente con las plantillas nativas de Godot `4.8` ya instaladas en el equipo sin depender de descargas Gradle en tiempo de compilación (con opción documentada si luego se usa Gradle).

---

### 5. Criterios de Aceptación Verificables (`CA`)
- **`CA-01` (Configuración Visual y Presets):** `DataManager` carga y valida `visual_config.json` (2 biomas, 8 perfiles vehiculares, 3 presets de calidad y 3 niveles de humo).
- **`CA-02` (8 Siluetas Vehiculares + Torreta + Humo de Daño):** Instanciar y equipar los 8 `vehicle_id` actualiza nodos visuales sin alterar `CollisionShape3D` ni `MonsterSlot*`; bajar HP activa los niveles de humo esperados sin `runtime_allocations`.
- **`CA-03` (Pista Remasterizada y Transición de Bioma):** Los 7 chunks mantienen sus dimensiones/anclajes exactos de `SPEC-001` y `EnvironmentController` interpola cielo/niebla entre `City` y `Desert`.
- **`CA-04` (Mutantes y Obstáculos Remasterizados + `TypeTag`):** Los 18 `MutantData` y 4 obstáculos utilizan materiales compartidos pre-cacheados, distinguen accesorios (`ClawArms`, `BombPack`, `RegenHalo`) y respetan la visibilidad configurada de `TypeTag`.
- **`CA-05` (UI Theme + Limpieza + Telemetría `DebugHUD`):** Todas las escenas UI cargan `wasteland_theme.tres` sin advertencias; `ui/game_over_overlay.*` eliminado sin referencias rotas; `DebugHUD` muestra FPS/draw calls al activarse.
- **`CA-06` (Audio Motor + Música + Persistencia Calidad):** `AudioManager` pre-genera SFX UI, loop de motor y loop musical en arranque; `SaveManager` guarda y restaura `graphics_quality`, `music_volume` y `music_muted`.
- **`CA-07` (*Zero-GC* en Carrera Remasterizada):** Simulación de 20 km con cambios de bioma, daño progresivo (humo), disparos, `Nitro`, `Shock`, `Headstart` y reinicios reporta **`PoolManager.runtime_allocations == 0`**.
- **`CA-08` (Exportación APK `arm64-v8a` Válida):** `godot --headless --export-debug "Android"` (vía `tools/export_android.sh`) genera `builds/mutant-roadkill-remastered-debug.apk` con exit code `0`; inspección ZIP (`unzip -l`) confirma presencia de `lib/arm64-v8a/libgodot_android.so`, ausencia de `armeabi-v7a`, icono válido y `AndroidManifest` con `VIBRATE` y orientación landscape.
- **`CA-09` (No Regresión Total):** `verify_spec001.gd`, `verify_spec002.gd`, `verify_spec003.gd` y `verify_spec004.gd` pasan al 100% con 0 errores.

---

## Parte B — PLAN

### 1. Arquitectura de Módulos (`SPEC-005`)

```text
src/mutant-roadkill-remaster/
├── project.godot                       [EDITAR: multi_bounce_occlusion=false, keep_screen_on=true, icon actualizado]
├── export_presets.cfg                  [EDITAR: package ID, nombre, versión, íconos, vibrate=true, edge_to_edge=true, ruta builds/]
├── icon.svg                            [REEMPLAZAR: SVG vectorial limpio postapocalíptico]
├── assets/
│   ├── icons/                          [NUEVO: icon_main_192.png, icon_adaptive_fg_432.png, icon_adaptive_bg_432.png, splash_1080.png]
│   ├── shaders/                        [NUEVO: road_asphalt.gdshader, building_facade.gdshader, desert_terrain.gdshader, energy_pulse.gdshader]
│   ├── materials/                      [NUEVO: MaterialLibrary / recursos .tres compartidos y pre-cacheados]
│   └── themes/
│       └── wasteland_theme.tres        [NUEVO: Theme unificado postapocalíptico para todas las pantallas]
├── data/
│   └── visual_config.json              [NUEVO: atmósferas City/Desert, 8 perfiles vehiculares, niveles de humo, presets Low/Medium/High]
├── core/
│   ├── data_manager.gd                 [EXTENDER: carga y getters tipados de visual_config.json]
│   ├── save_manager.gd                 [EXTENDER: graphics_quality, music_volume, music_muted]
│   ├── audio_manager.gd                [EXTENDER: loop motor reactivo + loop música + SFX UI con control independiente]
│   └── graphics_quality_manager.gd     [NUEVO Autoload (o componente en GreyboxMain): aplica Low/Medium/High al Viewport y DirectionalLight3D]
├── gameplay/
│   ├── greybox_main.gd / .tscn         [EXTENDER: EnvironmentController, paso de telemetría a DebugHUD y modulación de motor]
│   ├── environment/
│   │   └── environment_controller.gd   [NUEVO: interpolación cielo/luz/niebla City <-> Desert y ajuste de sombras]
│   ├── vehicle/
│   │   ├── car_visual_builder.gd       [NUEVO: construye/actualiza siluetas de los 8 vehículos, ruedas, luces, torreta, llama Nitro, aura Shock y humo daño]
│   │   └── car_controller.gd / .tscn   [EXTENDER: integrar CarVisualBuilder, rotación visual de ruedas y 3 niveles de humo]
│   ├── track/
│   │   └── chunk_*.tscn (x7)           [REMASTERIZAR: mallas detalladas con shaders/materiales compartidos, farolas, chevrones y paisaje desértico]
│   ├── obstacles/
│   │   └── obs_*.tscn (x4)             [REMASTERIZAR: carrocerías oxidadas, barreras con franjas de peligro, sombras optimizadas]
│   ├── mutants/
│   │   └── mutant.gd / .tscn           [REMASTERIZAR: silueta compuesta, animación procedural Zero-GC, materiales pre-cacheados, TypeTag configurable]
│   ├── powerups/
│   │   └── collectible_pickup.gd/.tscn [REMASTERIZAR: geometría/emisión distinguible por power-up y rotación limpia]
│   └── vfx/
│       └── vfx_effect.gd / .tscn       [MEJORAR: desactivar cast_shadow, forma/degradado suavizado dentro del pool]
└── ui/
    ├── *.tscn (8 pantallas)            [APLICAR theme = wasteland_theme.tres y pulido de jerarquía visual]
    ├── settings_menu.gd / .tscn        [EXTENDER: selector Calidad Gráfica (Low/Medium/High) + Volumen/Mute Música]
    ├── debug_hud.gd / .tscn            [EXTENDER: mostrar FPS, frame ms, draw calls y preset activo]
    └── game_over_overlay.gd / .tscn    [ELIMINAR: archivo obsoleto sin uso tras SPEC-004]
```

### 2. Presets Gráficos Móviles (`GraphicsQualityManager`)
| Parámetro | `Low` (Gama baja / ahorro batería) | `Medium` (**Por defecto recomendado**) | `High` (Gama media-alta 60/120 Hz) |
|---|---|---|---|
| `viewport.scaling_3d_scale` | `0.75` | `0.90` | `1.00` |
| `directional_shadow` (`DirectionalLight3D`) | `shadow_enabled = false` | `shadow_enabled = true` (`SHADOW_ORTHOGONAL` 1 split, `65 m`) | `shadow_enabled = true` (`SHADOW_PARALLEL_2_SPLITS`, `110 m`) |
| `msaa_3d` | `MSAA_DISABLED` | `MSAA_DISABLED` | `MSAA_2X` |
| Decoración secundaria (`vis_range`) | `95 m` (reducida) | `165 m` | `250 m` |
| Humo daño / chispas (`VfxPool`) | Intervalo `2.0×` (menos spawn) | Estándar (`1.0×`) | Denso dentro del cap de `64` |

### 3. Pipeline de Exportación Android (`arm64-v8a`)
- Herramienta CLI: `godot --headless --path src/mutant-roadkill-remaster --export-debug "Android" ../../builds/mutant-roadkill-remastered-debug.apk` automatizada en `tools/export_android.sh` (con soporte opcional de `--release` si el usuario provee su propio keystore mediante variables de entorno fuera de Git).
- Script de generación determinista de íconos PNG desde GDScript (`Image` RGBA8) o SVG rasterizado para asegurar recursos presentes sin depender de herramientas externas de diseño.
- Validación de paquete resultante: verificación de contenido `arm64-v8a`, manifest (`VIBRATE`, orientación landscape) y guía paso a paso para instalación y captura de logs en dispositivo real (`adb install -r` y `adb logcat -s godot`).

---

## Parte C — TASKS (Ordenadas por Dependencias)

- [ ] **`T-501` — Configuración `.gitignore`, `project.godot` y `visual_config.json`:**
  Exigir exclusión de `builds/*.apk`/`*.keystore` en `.gitignore`, ajustar parámetros móviles en `project.godot`, crear `data/visual_config.json` y añadir getters tipados en `DataManager`.
- [ ] **`T-502` — Shaders Móviles y Biblioteca de Materiales Compartidos:**
  Crear `road_asphalt.gdshader`, `building_facade.gdshader`, `desert_terrain.gdshader`, `energy_pulse.gdshader` y `MaterialLibrary` pre-cacheada (sin asignaciones en runtime).
- [ ] **`T-503` — Remaster de los 8 Vehículos (`CarVisualBuilder`) + Humo de Daño:**
  Construir siluetas detalladas por `vehicle_id`, ruedas giratorias, evolución visual de torreta `Lv1..6`, escape Nitro, aura Shock y 3 niveles de humo de daño (`CarBrokenSmokeData`), manteniendo intactos hitboxes y slots.
- [ ] **`T-504` — Remaster de los 7 Chunks de Pista y `EnvironmentController`:**
  Actualizar mallas, señales de curva 90°, alumbrado urbano y paisaje desértico en los 7 `.tscn`, más interpolación atmosférica continua entre `City` y `Desert`.
- [ ] **`T-505` — Remaster de Obstáculos, Mutantes, Coleccionables y VFX:**
  Actualizar los 4 obstáculos, silueta articulada/accesorios/animación procedural *Zero-GC* de mutantes (eliminando duplicación de materiales por spawn y controlando `TypeTag`), siluetas de pickups y optimización de sombras en `VfxEffect`.
- [ ] **`T-506` — Tema UI Postapocalíptico (`wasteland_theme.tres`), Telemetría `DebugHUD` y Limpieza:**
  Aplicar `wasteland_theme.tres` en las 8 pantallas UI, ampliar `DebugHUD` con FPS/*draw calls* y eliminar `ui/game_over_overlay.gd/.tscn`.
- [ ] **`T-507` — `GraphicsQualityManager` + `SaveManager` + `SettingsMenu`:**
  Implementar presets `Low`/`Medium`/`High`, persistir `graphics_quality`, `music_volume` y `music_muted` en `SaveManager` y exponer controles en `SettingsMenu`.
- [ ] **`T-508` — Audio Reactivo de Motor, Música Industrial y SFX UI (`AudioManager`):**
  Pre-generar loop de motor modulado por velocidad/Nitro, loop musical opcional y tonos UI sin asignaciones en carrera.
- [ ] **`T-509` — Branding, Íconos Android (`assets/icons/`), `export_presets.cfg` y `tools/export_android.sh`:**
  Generar íconos PNG 192/432 + splash + `icon.svg`, completar `export_presets.cfg` (`arm64-v8a`, `permissions/vibrate=true`, `package/unique_name`, `edge_to_edge=true`) y crear script `tools/export_android.sh`.
- [ ] **`T-510` — Suite de Verificación `tools/verify_spec005.gd`, Exportación APK y No Regresión:**
  Ejecutar `verify_spec005.gd`, exportar APK debug `arm64-v8a`, inspeccionar manifest/ABIs dentro del APK y re-ejecutar `verify_spec001..004.gd` al 100%.

---

## Parte D — VERIFY (Protocolo de Validación)

1. **Importación limpia en Godot 4.8:**
   `HOME=/tmp/godot_verify godot --headless --path src/mutant-roadkill-remaster --import --quit`
2. **Verificación automatizada `SPEC-005` (`CA-01`..`CA-07`):**
   `HOME=/tmp/godot_verify godot --headless --path src/mutant-roadkill-remaster -s ../../tools/verify_spec005.gd`
3. **Suite de regresión completa (`CA-09`):**
   Ejecutar secuencialmente `verify_spec001.gd`, `verify_spec002.gd`, `verify_spec003.gd` y `verify_spec004.gd` (100% PASS, `runtime_allocations == 0`).
4. **Exportación y auditoría del APK `arm64-v8a` (`CA-08`):**
   - `bash tools/export_android.sh debug`
   - Verificar con `unzip -l builds/mutant-roadkill-remastered-debug.apk | grep -E "lib/|AndroidManifest"` que exista únicamente `lib/arm64-v8a/`.
5. **Prueba en dispositivo físico vía ADB (cuando el usuario conecte su teléfono):**
   - `adb install -r builds/mutant-roadkill-remastered-debug.apk`
   - `adb logcat -c && adb logcat -s godot AndroidRuntime:E`
   - Validar: FPS estables, rotación landscape, calibración de acelerómetro/*Tilt*, giro 90° por *Swipe*, vibración háptica y pantalla siempre encendida.

---

## Decisiones Pendientes de Confirmación (Antes de Implementar `SPEC-005`)

1. **Enfoque de arte 3D (*Clean-Room*):**
   - **Opción A (Recomendada):** Remaster *Low-Poly* estilizado **100% autocontenido en Godot**, usando mallas compuestas detalladas (siluetas únicas para los 8 vehículos, mutantes articulados con accesorios, obstáculos y props urbanos/desérticos) y shaders procedurales PBR ligeros, sin dependencias de descarga externas.
   - **Opción B:** Integrar packs `.glb` externos de licencia libre (ej. Kenney/Quaternius) que descargues o coloques en `src/mutant-roadkill-remaster/assets/`.
2. **Visibilidad de etiquetas flotantes (`TypeTag`) sobre mutantes:**
   - **Opción A (Recomendada):** Ocultar `TypeTag` en partida normal para lograr estética remasterizada limpia (las siluetas, accesorios, halos `_R` y colores distinguen cada tipo) y mostrarlo automáticamente cuando esté activo el *Debug Overlay* (`[F3]`).
   - **Opción B:** Mantener `TypeTag` visible siempre sobre los mutantes también en el remaster.
3. **Audio ambiental (motor dinámico + música sintetizada):**
   - **Opción A (Recomendada):** Añadir sonido continuo de motor reactivo a la velocidad/*Nitro* + pista musical rítmica industrial sintetizada (opcional, con control independiente de volumen y *mute* en `SettingsMenu`).
   - **Opción B:** Mantener únicamente los 12 SFX actuales de `SPEC-003` + clics de UI.
4. **Exportación Android (`export_presets.cfg`) y prueba en dispositivo:**
   - ¿Te parece bien usar `com.remaster.mutantroadkill` como `package/unique_name` para la exportación Debug `arm64-v8a`?
   - ¿Deseas que durante `SPEC-005` dejemos generado el APK **Debug** firmado automáticamente listo para instalar por USB/`adb` (y probarlo juntos si conectas el móvil por `adb`), o prefieres configurarlo también con un keystore propio de *Release*?
