# ADR-001 — Arquitectura Arcade del Vehículo, Pista Cardinal con Giros 90° y Renderizador Móvil

- **ID:** `ADR-001`
- **Estado:** `Aprobado`
- **Fecha:** `2026-12-18`
- **Relacionado con:** [SPEC-001-base-architecture-greybox.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/specs/SPEC-001-base-architecture-greybox.md), [GDD_Reference.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/reference/GDD_Reference.md)

---

## 1. Decisión 1 — Cinemática Arcade en `CharacterBody3D` vs. `VehicleBody3D`

### Contexto
En el APK original (`libunity.so` / PhysX 2.x), aunque la base usaba `WheelCollider`, toda la experiencia era estrictamente arcade sobre carril:
- El coche acelera automáticamente por escalones de distancia (`_speedGrades`: `40–70 m/s`).
- El movimiento lateral está acotado al ancho de la calzada (`_roadWidth = 24.0 m`, `k_max_offset_x = ±12.0 m`, raspado/borde en `±11.0 m`).
- Al entrar en una intersección y ejecutar *swipe*, el coche pasa al estado `AutoCornering` trazando un giro controlado de 90° (`k_corner_radius = 30.0 m`).
- En `SPEC-002`, los mutantes *Jumper* aplican inclinación controlada hasta `k_death_angle = 75.0°`.

### Decisión
Implementar el vehículo sobre **`CharacterBody3D`** con cinemática arcade determinista en `_physics_process` y un subnodo `VisualRoot` para animación procedimental (balanceo de carrocería, cabeceo, giro y rotación de 4 ruedas, más el canal futuro `mutant_tip_roll_deg`).

### Consecuencias
- **Pros:**
  - Cero inestabilidad (*jitter*) o penetraciones de físicas de ruedas a altas velocidades (`40–70 m/s` y `300 m/s` en Headstart).
  - Control exacto de `±12.0 m`, de la trayectoria en arco circular durante `AUTO_CORNERING` y de la inclinación hasta `75°` en `SPEC-002`.
  - Coste mínimo de CPU en Android y cero picos de memoria.
- **Contras:**
  - No hay simulación física de suspensión independiente; la sensación de peso, baches y agarre se logra mediante curvas de respuesta lateral y resortes visuales procedimentales.

---

## 2. Decisión 2 — Pista por Ejes Cardinales, `CornerT` con Previsualización y *Floating Origin*

### Contexto
Tras la confirmación del usuario de mantener el gesto *Swipe* para girar 90° en intersecciones urbanas (`Swipe to Turn`), la autopista no es una línea recta infinita en `-Z`, sino un grafo ortogonal que puede girar hacia `0°, 90°, 180°, 270°` y superar los `20,000 m` acumulados (riesgo de pérdida de precisión `float32` en GPU/físicas). Además, en intersecciones en T (`CornerT`), ambos brazos deben ser visibles antes de que el jugador elija izquierda o derecha.

### Decisión
1. **Alineación cardinal discreta:** Todo chunk se instancia alineado a múltiplos de `90°` (`heading_idx ∈ {0, 1, 2, 3}` sobre el plano XZ).
2. **Métricas geométricas de referencia (`GDD_Reference.md`):**
   - Chunk recto: `80.0 m` de largo × `24.0 m` de ancho (`±12.0 m`).
   - Intersecciones (`CornerL`, `CornerR`, `CornerT`): huella de `100.0 m × 100.0 m` (`k_corner_width = 100.0 m`), entrada a `50.0 m` del centro de intersección (`k_corner_start_distance = 50.0 m`), alerta a `65.0 m` (`k_corner_alert_distance = 65.0 m`), zona muerta a `10.0 m` (`k_corner_dead_distance = 10.0 m`) y arco de giro `AutoCornering` con radio `30.0 m` (`k_corner_radius = 30.0 m`).
3. **Ventana deslizante + *Object Pooling* estricto:**
   - Se mantienen **6 chunks activos por delante** (~480 m, superando el fin de la niebla a `350 m`) y **1 chunk detrás** (~80 m), reciclados íntegramente mediante `PoolManager` sin `instantiate()`/`queue_free()` en carrera.
   - En `CornerT`, al entrar en la ventana de visibilidad se pre-colocan **2 chunks rectos** en cada rama (izquierda y derecha). Al ejecutar el *swipe*, la rama elegida continúa la generación infinita y la rama descartada se recicla al pool en cuanto queda detrás de cámara.
4. ***Floating Origin* (`500.0 m`):**
   - Cuando la distancia XZ del jugador respecto al origen supera `500.0 m` y el vehículo está en estado `NORMAL` (nunca durante `AUTO_CORNERING` para evitar saltos en la interpolación del arco), `TrackGenerator` traslada a `CarController` y a todos los nodos contenidos en `WorldRoot` por `-offset_xz`.
   - La distancia total de carrera (`distance_meters`) se acumula de forma incremental en `float` (64 bits en GDScript), independiente de las coordenadas mundiales.

### Consecuencias
- **Pros:** Precisión numérica constante sin límite de distancia; visualmente impecable al aproximarse a cruces en T; 100% compatible con *Object Pooling*.
- **Contras:** Todos los objetos dinámicos futuros (mutantes, obstáculos, proyectiles, pickups) deberán residir bajo `WorldRoot` para desplazarse solidariamente en cada *shift* de origen.

---

## 3. Decisión 3 — Renderizador Gráfico de Godot 4.x y Perfil Android

### Contexto
`Context.md` fija como objetivo **Godot Engine 4.x** para Android 14/15/16+ (`arm64-v8a`, `minSdk 26`, `targetSdk 35+`) a 60/120 FPS constantes. En la máquina de desarrollo actual no hay ningún binario de Godot 4.x instalado todavía.

### Decisión (Confirmada)
- **Versión del motor:** **Godot `4.8.stable`** (`src/mutant-roadkill-remaster/`).
- **Motor de físicas 3D:** **Jolt Physics** (configurado por defecto en el proyecto).
- **Renderizador confirmado:** **`mobile`** (`Forward Mobile` sobre Vulkan) en `src/mutant-roadkill-remaster/project.godot`, optimizado para SoCs `arm64-v8a` modernos con Android 8.0+ / 14–16+.

### Consecuencias
- Definir el renderizador y la versión exacta de Godot 4.x antes de ejecutar `T-01` evita reajustar materiales, niebla y sombras en fases posteriores (`SPEC-005`).
