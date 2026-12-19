# Context.md — Proyecto: Mutant Roadkill Remastered (SDD)

## 1. Visión General del Proyecto
Este proyecto consiste en desarrollar desde cero un **remaster / remake moderno** inspirado en *Mutant Roadkill* (2012), diseñado de forma nativa para dispositivos **Android actuales (Android 14/15/16+, arquitectura `arm64-v8a`)**.

El objetivo no es portar ni parchear binarios heredados de 32 bits, sino **reconstruir el juego con arquitectura limpia**, físicas y controles pulidos, soporte para pantallas panorámicas modernas (20:9 / 21:9), rendimiento estable a 60/120 FPS y funcionamiento **100 % offline** (sin dependencia de servidores externos ni microtransacciones obligatorias).

---

## 2. Uso del APK Original (Política de Referencia *Clean-Room*)
El repositorio cuenta con una carpeta local de solo lectura donde se almacena el APK original desempaquetado mediante `apktool` / `jadx`:

* **Ruta de referencia:** `./reference/apk_unpacked/` (excluida del control de versiones mediante `.gitignore`).

### Qué DEBE hacer Antigravity con el APK desempaquetado
* **Análisis de diseño y balance:** Inspeccionar archivos de configuración, tablas, strings, recursos y estructura de datos para extraer parámetros reales del juego original (tipos de mutantes, curva de dificultad, estadísticas de vehículos, costos de mejora, duración de *power-ups*, flujo de pantallas y estructura de oleadas).
* **Documentación de referencia:** Sintetizar los hallazgos en documentos Markdown dentro de `./docs/reference/` antes de diseñar cada especificación.

### Qué NO DEBE hacer Antigravity
* **No intentar recompilar ni parchear librerías nativas (`.so`) de 32 bits (`armeabi-v7a`).**
* **No copiar código decompilado (Java/Smali)** directamente al código fuente del nuevo proyecto. Toda la lógica debe reescribirse de forma limpia e idiomática.
* **No depender de los assets propietarios del APK para producción:** Durante el prototipado (*greybox*) se usarán primitivas geométricas y *placeholders*. Los assets finales (modelos 3D, texturas, UI, audio) deberán ser originales o con licencia libre/compatible si el proyecto se distribuye públicamente.

---

## 3. Metodología: Spec-Driven Development (SDD)
Todo el desarrollo se rige estrictamente por **Spec-Driven Development**. Antigravity actúa como arquitecto y desarrollador asistido bajo las siguientes reglas no negociables:

1. **Ninguna línea de código sin especificación aprobada:** Antes de implementar cualquier mecánica, sistema o pantalla, debe existir su especificación correspondiente en `./docs/specs/SPEC-XXX-<nombre>.md`.
2. **Ciclo obligatorio por cada módulo:**
   * **Specify:** Definir objetivo, requisitos funcionales/no funcionales, casos borde y criterios de aceptación verificables.
   * **Plan:** Diseñar arquitectura, nodos/escenas, esquemas de datos (JSON/Resources), contratos entre sistemas y decisiones técnicas (ADR si aplica).
   * **Tasks:** Descomponer el plan en tareas atómicas y ordenadas por dependencias.
   * **Implement:** Escribir código limpio, modular y acotado estrictamente a la tarea activa.
   * **Verify:** Comprobar criterios de aceptación en entorno de escritorio y/o dispositivo Android real.
3. **Fuente única de verdad:** Si durante la implementación cambia un requisito o parámetro de balance, se debe actualizar primero la especificación o el archivo de datos correspondiente antes de modificar la lógica.

---

## 4. Stack Tecnológico y Plataforma Objetivo
*(Si se decide cambiar de motor antes de iniciar `SPEC-001`, actualizar esta sección primero).*

* **Motor recomendado:** **Godot Engine 4.x** (Renderizador *Mobile* / *Compatibility* con Vulkan/OpenGL ES 3 según rendimiento objetivo).
  * *Justificación para SDD + Antigravity:* Las escenas (`.tscn`), recursos (`.tres`) y scripts (`.gd`) son archivos de texto plano legibles, versionables y editables directamente por agentes sin depender de formatos binarios opacos.
* **Lenguaje principal:** GDScript con tipado estático estricto (`class_name`, tipos explícitos en variables, parámetros y retornos).
* **Datos y configuración:** Archivos JSON o recursos `.tres` desacoplados del código fuente.
* **Plataforma objetivo:**
  * Android `arm64-v8a` (64 bits nativo).
  * `minSdk`: 26+ (Android 8.0+) | `targetSdk`: 35+ (Android 15/16).
  * Orientación: Horizontal (*Landscape*), con soporte dinámico para *safe areas* (*notch*, cámara perforada y barras de gestos).
* **Herramientas de apoyo:** `apktool`, `jadx` (análisis estático en `./reference/`), Git y `adb` (instalación, pruebas y lectura de `logcat`).

---

## 5. Diseño Core del Juego (Dominio del Proyecto)
*Mutant Roadkill* es un juego **arcade de conducción y combate infinito (*endless combat racer*)** en tercera persona ambientado en una carretera postapocalíptica.

### Bucle Principal (*Core Gameplay Loop*)
1. El jugador conduce un vehículo armado a alta velocidad por una autopista en ruinas generada proceduralmente.
2. Esquiva obstáculos estáticos (autos destruidos, barreras, escombros) mientras atropella o dispara a oleadas crecientes de mutantes.
3. Recolecta moneda de carrera (chatarra/créditos) y activa *power-ups* y habilidades (nitro, descarga eléctrica, súper bomba, torreta de techo, armas del conductor, kit de reparación y bolsas de monedas).
4. Si los mutantes o choques destruyen la armadura del vehículo, la partida termina y se otorga la recompensa acumulada.
5. En el garaje (offline), el jugador invierte las ganancias en mejorar estadísticas o desbloquear nuevos vehículos y repite la carrera llegando más lejos.

### Sistemas Clave a Reconstruir
* **Conducción y Controles:**
  * Dirección principal por inclinación del dispositivo (acelerómetro/giroscopio con calibración y sensibilidad configurable).
  * Opción alternativa de controles táctiles (botones izquierda/derecha) para accesibilidad.
  * **Giro de 90° en intersecciones (*Swipe to Turn*):** Gesto *swipe* izquierda/derecha fiel al APK original para tomar curvas de 90° (izquierda, derecha e intersecciones en T) en zona urbana dentro de la ventana activa de giro.
  * **Expulsión de mutantes adheridos:** Raspado lateral únicamente contra obstáculos en la calzada (*Scrape off mutants!*) y expulsión centrífuga al ejecutar un giro de 90° en dirección contraria al costado donde cuelga el mutante (además de disparos del arma del conductor, Nitro y descarga eléctrica en `SPEC-003`). El roce contra guardarraíles no expulsa mutantes.
  * **Abstracción de Input:** Todo control móvil debe estar mapeado a acciones abstractas que también funcionen con teclado/mouse en PC para facilitar pruebas rápidas.
* **Generación Procedural de Carretera:**
  * Sistema modular por tramos (*chunks*) con tramos rectos, intersecciones de 90° (izquierda, derecha y T), transiciones entre biomas (Ciudad y Desierto) y generación controlada de obstáculos y puntos de *spawn*.
* **Arquetipos de Mutantes:**
  * *Jumpers* (incluye *Wander*/*Lucky*, niveles 1–3 y variantes regenerativas `_R`: saltan a los 4 slots del vehículo y aplican fuerza de vuelco hasta 75°; se expulsan raspando contra obstáculos/bordes o con armas/power-ups).
  * *Claws / ThickArmor* (niveles 1–3 y variantes `_R`: pesados que se aferran al vehículo y golpean la armadura cada 3.0–3.5 s).
  * *Bombers / Explosion* (niveles 1–3 y *BigBombMutant* de daño letal instantáneo: corren por la calzada y explotan al contacto; requieren esquive o eliminación a distancia).
* **Progresión y Persistencia Offline:**
  * Guardado local en JSON con validación de integridad y migración de versión de esquema.
  * Balance reajustado para progresión justa sin muros de pago (*paywalls*).

---

## 6. Estructura del Repositorio
```text
mutant-roadkill-remastered/
├── Context.md                  # Este archivo (contexto global para Antigravity)
├── .gitignore                  # Debe ignorar reference/apk_unpacked/ y builds/
├── reference/
│   └── apk_unpacked/           # [SOLO LECTURA - IGNORADO POR GIT] APK original desempaquetado
├── docs/
│   ├── reference/              # Hallazgos de ingeniería inversa (GDD_Reference.md, tablas de balance)
│   ├── adr/                    # Architectural Decision Records
│   └── specs/                  # Especificaciones SDD (SPEC-000, SPEC-001, ...)
├── src/                        # Proyecto Godot 4.x (project.godot, escenas, scripts, shaders)
│   ├── core/                   # Autoloads, EventBus, SaveManager, InputManager, PoolManager
│   ├── data/                   # JSON / .tres con balance de vehículos, enemigos, armas y oleadas
│   ├── gameplay/               # Vehículo, carretera procedural, enemigos, armas, power-ups
│   ├── ui/                     # HUD responsivo, menú principal, garaje, ajustes, pausa
│   └── assets/                 # Modelos, texturas, materiales, audio y fuentes propias
└── tools/                      # Scripts auxiliares (análisis de APK, validación de datos, export)
```

---

## 7. Hoja de Ruta de Especificaciones (Roadmap SDD)
Cada fase se completa y valida antes de abrir la siguiente:

* **`SPEC-000` — Auditoría Técnica del APK Original:**
  Inspeccionar `./reference/apk_unpacked/`, documentar inventario de vehículos, enemigos, *power-ups*, fórmulas de dificultad, pantallas y flujo de economía en `./docs/reference/GDD_Reference.md`.
* **`SPEC-001` — Arquitectura Base y Prototipo *Greybox*:**
  Configuración del proyecto, `InputManager` (teclado + *tilt* + *swipe* 90°), físicas arcade del vehículo, cámara trasera dinámica y generador infinito de tramos de carretera (rectas, intersecciones L/R/T y biomas) con *Object Pooling*.
* **`SPEC-002` — Sistema de Combate, Obstáculos y Mutantes:**
  Máquina de estados y *pooling* de enemigos, colisiones, daño a la armadura, mecánica de mutantes adheridos + raspado únicamente contra obstáculos y expulsión centrífuga en giros de 90°, *spawner* basado en distancia/dificultad y flujo de *Game Over*.
* **`SPEC-003` — Power-Ups, Armas y *Game Feel*:**
  Implementación de nitro, habilidades activas/pasivas, retroalimentación visual y táctil (*screen shake*, *hitstop* sutil, partículas, vibración háptica y audio reactivo).
* **`SPEC-004` — Economía Offline, Garaje y UI Responsiva:**
  Sistema de guardado local, garaje con mejoras y selección de vehículos, HUD adaptable a pantallas panorámicas/notches, calibración de acelerómetro y menú de ajustes.
* **`SPEC-005` — Remaster Visual, Optimización Móvil y Exportación Android:**
  Reemplazo de *greybox* por arte remasterizado, iluminación y shaders optimizados para GPU móvil, perfilado de memoria/FPS (objetivo 60 FPS constantes), exportación `arm64-v8a` y pruebas en dispositivo físico vía ADB.

---

## 8. Reglas de Ingeniería y Restricciones para Antigravity
* **Diseño *Data-Driven*:** Prohibido *hardcodear* parámetros de jugabilidad (velocidades, vida, daño, precios, tasas de aparición). Todo parámetro ajustable debe residir en `./src/data/`.
* **Rendimiento Móvil Primero (*Zero GC Spikes*):** Usar **Object Pooling** obligatorio para mutantes, obstáculos, proyectiles, partículas y tramos de carretera. Evitar instanciar y destruir nodos continuamente en `_process` o `_physics_process`.
* **Bajo Acoplamiento:** Comunicar sistemas mediante señales o un `EventBus` centralizado (por ejemplo: `enemy_killed`, `player_damaged`, `powerup_activated`, `run_ended`) para mantener desacoplados gameplay, audio y UI.
* **Código Tipado y Documentado:** Usar tipado estático en GDScript, nombres descriptivos y funciones cortas con responsabilidad única.
* **Resolución de Ambigüedades:** Ante cualquier decisión de diseño no definida en el APK ni en la especificación activa, Antigravity debe detenerse, presentar las opciones con pros/contras y pedir confirmación antes de implementar.