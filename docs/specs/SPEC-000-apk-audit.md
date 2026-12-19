# SPEC-000 — Auditoría Técnica del APK Original (*Mutant Roadkill* v1.1.2)

- **ID:** `SPEC-000`
- **Título:** Auditoría Técnica del APK Original (`com.glu.wasteland` v1.1.2)
- **Estado:** `Aprobada / Cerrada`
- **Metodología:** Spec-Driven Development (SDD) — Política *Clean-Room* (`Context.md`)
- **Objetivo de fase:** Establecer la fuente única de verdad (*Clean-Room*) en [GDD_Reference.md](file:///home/byron1/Repositorios/mutant-roadkill-remastered/docs/reference/GDD_Reference.md) antes de escribir código o crear el proyecto Godot.
- **Objeto analizado:** `com.glu.wasteland` v1.1.2 (motor Unity `3.5.1f2` Mono, Android `armeabi-v7a`).

---

## 1. Objetivos

1. **Identificar la arquitectura técnica real** del APK original: capas Java (`jadx_src/sources/com/glu/`), ensamblados Managed `.NET` (`assets/bin/Data/Managed/`), AssetBundles `UnityWeb` (`assets/Bundles/`) y dependencias nativas `.so`.
2. **Extraer y documentar en `docs/reference/GDD_Reference.md`** el inventario verificado del juego original:
   - Vehículos (8) y sistema de mejoras globales.
   - Tipos de mutantes (18 definiciones en 3 arquetipos), estados y mecánicas de ataque.
   - Power-ups, armas (`InCarWeapon` / `OnCarWeapon`), medidor de energía y consumibles.
   - Curva de dificultad por distancia (13 tiers), zonas/biomas (`City`, `Desert`), secuencias de pista y obstáculos.
   - Economía (SC, HC, Estrellas), misiones (61) y cofres (3).
   - Flujo completo de pantallas, tutoriales (9) e inventario de audio.
3. **Clasificar con precisión las fuentes de datos**: distinguir qué parámetros residen en texto plano, cuáles en formatos binarios serializados legibles (`UnityWeb`/`.dll`) y qué mecánicas dependen de librerías nativas (`.so`) y requerirán estimación o calibración de diseño en `SPEC-001`.

---

## 2. Alcance y Restricciones (*Clean-Room*)

### Incluido en el alcance
- `reference/apk_unpacked/assets/` (archivos `.xml`, `.properties`, `.html`, `.js`, `.json`, `bin/Data/Managed/*.dll` y `Bundles/*`).
- `reference/apk_unpacked/jadx_src/sources/com/glu/` (wrappers Android/Unity, JNI `GWallet`, IAP y launcher).

### Excluido explícitamente
- `reference/apk_unpacked/jadx_src/resources/` (duplicado de recursos).
- Paquetes de terceros (`burstly`, `inmobi`, `jackson`, `flurry`, `tapjoy`, `millennial`, `jumptap`, `playhaven`, `springframework`).
- Desensamblado, recompilación o parcheo de binarios nativos `.so` de 32 bits (`armeabi-v7a`).
- Creación del proyecto Godot (`project.godot`, `src/`, escenas `.tscn`, scripts `.gd`) o copia de código/assets propietarios al repositorio.

---

## 3. Requisitos Funcionales y No Funcionales de la Auditoría

### Requisitos Funcionales
- **RF-01 (Arquitectura y dependencias nativas):** Documentar la separación entre capa Java, Managed `.NET` (`Assembly-CSharp.dll`, `Assembly-CSharp-firstpass.dll`, `Assembly-UnityScript.dll`), `UnityWeb` bundles y librerías `.so` (`libunity.so`, `libmono.so`, `libgwallet.so`), incluyendo llamadas `P/Invoke` y JNI.
- **RF-02 (Vehículos y mejoras):** Inventariar los 8 vehículos con sus estadísticas físicas (`CarControllerData`, `VehicleData`, `CarStateData`), velocidades por distancia (`_speedGrades`) y precios reales (base vs. `dynamic_store`).
- **RF-03 (Mutantes):** Documentar los 18 `MutantData`, sus 3 arquetipos activos (`Jumper`, `ThickArmor`, `Explosion`), estados (`Mutant+EState`), ataques (`DragAttackInfoData`, `Pound`, `Explosive`) y constantes de `MutantLevelData`.
- **RF-04 (Armas y Power-ups):** Inventariar los 6 niveles de `InCarWeapon`, 6 niveles de `OnCarWeapon`, los 6 árboles de mejora, la ruleta de energía (`HUDManagerData`), `CollectiblesLevelData_01` y los consumibles.
- **RF-05 (Zonas, pista y dificultad):** Mapear los 2 biomas (`City`, `Desert`), secuencias `TrackPatternLoop`, segmentos `PatternLoop` y la tabla de 13 tiers de oleadas de `MutantLevelData`.
- **RF-06 (Economía, misiones y cofres):** Detallar monedas (`SC`, `HC`, Estrellas), drops `PERFECT`, 61 misiones en 3 listas (`TaskFeaturedDataList`, `TaskDataList`, `TaskPurchaseDataList`), 3 cofres (`ChestData`) y diagnosticar paywalls a eliminar.
- **RF-07 (Flujo de pantallas, tutoriales y audio):** Documentar las 3 escenas Unity, el diagrama de estados/pantallas, los 9 tutoriales (`TutorialDataList`) y los 7 MP3 + 53 SFX.

### Requisitos No Funcionales
- **RNF-01 (Política Clean-Room):** Cero código decompilado (Java/Smali/C#) y cero assets propietarios copiados al repositorio.
- **RNF-02 (Trazabilidad):** Cada cifra documentada debe estar vinculada a su `ScriptableObject`, bundle o constante verificada en `Assembly-CSharp.dll`.

---

## 4. Casos Borde, Hallazgos Críticos y Ambigüedades para `SPEC-001`

1. **Override remoto `dynamic_store` (`StoreDataRemoterList`):**
   - Sobrescribe en runtime los costos definidos en `VehicleData` y `Item*Update`.
   - Ejemplos críticos: `Jeep` pasa de 50,000 SC a **200 HC**, `SUV_black` de 150,000 SC a **600 HC**, `Prime` a **800 HC**, y las mejoras `GoldBagUpdate` y `RepairKitUpdate` pasan de SC a **20–200 HC**.
   - **Acción en Remaster:** Al ser un juego 100% offline sin HC/IAP (`Context.md`), en `SPEC-004` se debe diseñar una tabla unificada en moneda única local (SC/Chatarra) + Estrellas.

2. **Bug en `ItemShock._data` del APK original:**
   - El arreglo `_data` de `ItemShock` referencia `@ShockData_2` dos veces (niveles 2 y 3) y omite `@ShockData_4` (aunque `ShockData_4` no existe o falta en la secuencia, saltando de `ShockData_3` a `ShockData_5`).
   - **Acción en Remaster:** Corregir la progresión a 6 niveles estrictamente crecientes en `SPEC-003`.

3. **Discrepancia de diseño en mecánica *Swipe* (APK original vs. `Context.md`) — RESUELTA POR EL USUARIO (2026-12-18):**
   - **APK original:** El gesto *Swipe* (`CarSteerGestureController`, tutoriales `left turn` / `right turn`) sirve para **girar 90° en intersecciones urbanas** (`Swipe to Turn`). Para quitarse mutantes colgados (`Jumper`/`Claw`), el jugador **los raspa contra obstáculos o bordes laterales** (`Scrape off mutants!`), o usa `Driver Weapon`, `Nitro` o `Shock`.
   - **Decisión aprobada:** Se mantiene el modelo original del APK (*Swipe* = girar 90° en intersecciones urbanas; expulsión de mutantes por raspado contra obstáculos/bordes + armas del conductor / Nitro / Shock). Decisión reflejada en `Context.md` y trasladada a `SPEC-001`.

4. **Claves de nombres de vehículos:**
   - `VehicleData._name` apunta a claves genéricas (`STR_STORE_GARAGE_CAR_MUSCLE`, `STR_STORE_GARAGE_CAR_SUV`, `STR_STORE_GARAGE_CAR_HUMMER`) ausentes en `LangDatabaseEN`. Los 8 vehículos se distinguen internamente por sus IDs, prefabs y `_description` en `CarControllerData` (`Old_muscle`, `Old_suv`, `Old truck`, `Jeep`, `Hummer_med`, `SUV_black`, `camaro`, `prime`).

5. **Arquetipos presentes en enums pero inactivos en v1.1.2:**
   - `MutantTypes` declara `BodyWorm`, `Titan`, `InvaderBug` y `HelicopterAI` existe en `Assembly-CSharp.dll`, pero `AreaData_01` / `level_01` / `AircraftLevelData_00` tienen la lista de helicópteros vacía y los 18 `MutantData` pertenecen exclusivamente a `Jumper`, `ThickArmor` y `Explosion`.

---

## 5. Criterios de Verificación

| ID | Criterio | Evidencia / Método de Comprobación | Estado |
|---|---|---|---|
| `CV-01` | `docs/specs/SPEC-000-apk-audit.md` existe con objetivos, alcance, requisitos, ambigüedades y criterios de verificación. | Inspección de archivo y tamaño > 0. | Cumplido |
| `CV-02` | `docs/reference/GDD_Reference.md` documenta los 6 dominios con fidelidad verificada contra los 175 `ScriptableObject`s de `0167bbf5`, 21 de `636117b2` y metadatos `.NET` de `Assembly-CSharp.dll`. | Contraste directo contra deserialización bit-exacta (`175/175`). | Cumplido |
| `CV-03` | No existe proyecto Godot (`project.godot`, `src/`) ni código/assets copiados del APK en el repositorio. | Árbol de archivos del workspace muestra únicamente `docs/`, `Context.md`, `.gitignore` y `reference/`. | Cumplido |
| `CV-04` | Se reporta explícitamente qué datos están en texto plano, cuáles en binarios serializados y qué mecánicas dependen de `.so` para estimarlas en `SPEC-001`. | Sección 8 de `GDD_Reference.md` y resumen final. | Cumplido |
| `CV-05` | `reference/apk_unpacked/` permanece intacto e ignorado por Git. | `reference/apk_unpacked/` intacto y listado en `.gitignore`. | Cumplido |
