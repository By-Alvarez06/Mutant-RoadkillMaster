# GDD Reference — *Mutant Roadkill* (APK v1.1.2 `com.glu.wasteland`)

> **Fuente Única de Verdad (*Clean-Room*):** Extraído mediante análisis estático de `reference/apk_unpacked/assets/` (175 `ScriptableObject`s verificados bit-exactamente de `Bundles/0167bbf5`, 21 de `Bundles/636117b2`, metadatos `.NET` de `Assembly-CSharp.dll` / `Assembly-CSharp-firstpass.dll` y archivos de configuración) y `reference/apk_unpacked/jadx_src/sources/com/glu/`.

---

## 1. Arquitectura Técnica del APK Original

- **Identificador de paquete:** `com.glu.wasteland` (`MUTANT+ROADKILL_1.1.2`).
- **Motor y renderizado:** **Unity `3.5.1f2` (Mono)** sobre OpenGL ES 2.0 (`assets/bin/Data/settings.xml`: `gles_mode=2`, `splash_mode=0`, `hide_status_bar=True`, `32bit_display=True`, `24bit_depth=False`, `default_aa=0`).
- **Capa Java (`jadx_src/sources/com/glu/`):** Envoltorio Android/Unity sin lógica de juego:
  - `UnityLauncherActivity` (extiende `UnityPlayerActivity`, soporte OBB mediante `properties`).
  - Utilidades y ciclo Android: `AJavaTools`, `ANotificationManager`, `NotificationReceiver`, `GluBackupAgent`.
  - Monetización y analítica: `AInAppPurchase` (`GoogleIAP`, `AmazonIAP`), `AAds`, `BurstlyGlu`, `PlayHavenGlu`, `TapjoyGlu`, `BrandBoostGlu`, `AFlurry`, `AmazonGlu`, `CustomGlu`.
  - Puente JNI de billetera: `GWallet` / `GWalletJNI` (`System.loadLibrary("gwallet")`).
- **Capa Managed (`assets/bin/Data/Managed/`):**
  - `Assembly-CSharp.dll`: 665 tipos, 4,986 métodos, 13 `P/Invoke` (solo IAP iOS `__Internal`). Contiene toda la lógica de gameplay, físicas vehiculares sobre Unity, IA de mutantes, spawners, tienda, misiones y controladores UI.
  - `Assembly-CSharp-firstpass.dll`: 304 tipos, 3,524 métodos, 61 `P/Invoke` (GameCenter/Notificaciones iOS `__Internal`, `gwallet` y `gwut`).
  - `Assembly-UnityScript.dll`: 16 tipos, 0 `P/Invoke`.
  - `LitJSON.dll`: serialización JSON.
- **Capa de Datos (`assets/Bundles/`):** 40 AssetBundles `UnityWeb` v3 (LZMA) indexados por `Bundles/index` (`AssetBundlesDatabase`):
  - `Bundles/0167bbf5` (`databases`, 256,133 B descomprimido): **175 `ScriptableObject`s** con todas las tablas de balance (vehículos, mutantes, armas, power-ups, niveles, pista, obstáculos, oleadas, tienda, `dynamic_store`, misiones, tutoriales y 5 idiomas `LangDatabaseEN/CN/CHT/JP/KO`).
  - `Bundles/636117b2` (UI/HUD/Cofres, 7,359,112 B descomprimido): **21 `ScriptableObject`s** (`HUDManagerData`, `ComboData`, `RecommendItemData`, 3 `ChestData`, 15 `ChestRewardData`) y prefabs de menús/HUD.
- **Capa Nativa (`.so`, `armeabi-v7a` 32 bits):**
  - `assets/libs/armeabi-v7a/libunity.so`: runtime Unity 3.5, PhysX 2.x, sensores, rendering y audio.
  - `assets/libs/armeabi-v7a/libmono.so`: runtime Mono de 32 bits.
  - `libgwallet.so`: librería nativa de monedero y telemetría de Glu (`GWallet.java` y `Assembly-CSharp-firstpass.dll`).

---

## 2. Vehículos y Sistema de Mejoras

### Modelo de progresión vehicular
Los vehículos **no poseen árboles de mejora individuales por coche**. La progresión en el garaje consiste en:
1. Comprar o desbloquear vehículos superiores (por **Estrellas** de misiones + **SC/HC**).
2. Mejorar **6 árboles globales de Power-Ups y Armas** (6 niveles cada uno) que aplican a cualquier vehículo conducido.

### Inventario completo de los 8 vehículos
Fuentes: `ItemDataList.vehicleList`, `VehicleData`, `CarControllerData`, `CarStateData` y `StoreDataRemoterList.dynamic_store`.

| Orden | Asset / ID | Ref. Interna (`_description`) | Req. Estrellas | Costo Base (`VehicleData`) | Costo Real (`dynamic_store`) | Armadura (`_maxHP`) | Masa Veh / Ctrl (kg) | Dimensiones W×L×H (m) | Vel. Base → Máx (`_speedGrades` m/s) | Vel. Nitro (m/s) | `steerMax` / `angleDiff` | Indicadores UI (Vel / Man / Arm) | Buff Pasivo |
|---:|---|---|---:|---|---|---:|---:|---|---:|---:|---|---|---|
| 0 | `Car` (`car01`) | `Old_muscle` | 0 | Gratis | Gratis | 2 | 1500 / 2100 | 2.4 × 5.15 × 1.65 | 40–42 → 60–62 (15 km) | 70 | 30° / 0.55 | 25% / 37.5% / 25% | Ninguno |
| 1 | `SUV` (`car02`) | `Old_suv` | 25 | 5,500 SC | **2,500 SC** | 2 | 2100 / 2100 | 2.4 × 5.15 × 2.00 | 42–44 → 62–64 (15 km) | 70 | 30° / 0.50 (`tractionV3=false`) | 50% / 50% / 25% | Ninguno |
| 2 | `Truck_old` (`Pickup`) | `Old truck` | 75 | 20,000 SC | **10,000 SC** | 3 | 2100 / 2500 | 2.4 × 5.15 × 2.00 | 46–48 → 64–66 (13 km) | 75 | **26°** / 0.60 | 50% / 25% / 37.5% | Ninguno |
| 3 | `Jeep` (`jeep`) | `Jeep` | 150 | 50,000 SC | **200 HC** | 3 | 2100 / 2400 | 2.4 × 5.15 × 2.00 | 44–46 → 64–66 (15 km, c/3 km) | 70 | 30° / 0.50 | 40% / 50% / 37.5% | Ninguno |
| 4 | `Hummer` (`car03`) | `Hummer_med` | 500 | 80,000 SC | **75,000 SC** | 4 | 2100 / 2500 | 2.4 × 5.15 × 2.10 | 44–46 → 64–66 (15 km) | 75 | 30° / 0.45 | 70% / 62.5% / 50% | Ninguno |
| 5 | `SUV_black` (`SUV_black`) | `Hummer_med` | 1000 | 150,000 SC | **600 HC** | 4 | 2100 / 2500 | 2.4 × 5.15 × 2.00 | 48–50 → 64–66 (13 km) | 75 | 30° / 0.45→0.55 | 90% / 75% / 50% | Ninguno |
| 6 | `Camaro` (`car_camaro`) | `camaro` | 0 | 0 SC (base) | **150,000 SC** | 5 | 1500 / 2600 | 2.4 × 5.15 × 1.65 | 52–54 → 68–70 (11 km) | 70 | 30° / **0.40** | 90% / 87.5% / 62.5% | **`FastMeter` (1.5× llenado medidor)** |
| 7 | `Prime` (`car_prime`) | `prime` | 0 | 0 SC (base) | **800 HC** | **6** | 1500 / **5500** | 2.4 × 5.15 × 1.65 | 46–48 → 66–68 (15 km) | 70 | 30° / 0.50 | 90% / 50% / 75% | Ninguno |

> **Nota sobre nombres:** `VehicleData._name` utiliza claves genéricas (`STR_STORE_GARAGE_CAR_MUSCLE`, `STR_STORE_GARAGE_CAR_SUV`, `STR_STORE_GARAGE_CAR_HUMMER`) ausentes en `LangDatabaseEN`; los vehículos se identifican en el juego por su ID, prefab 3D/tarjeta UI y `_description` en `CarControllerData`.

### Progresión de velocidad por distancia (`_speedGrades`)
Cada vehículo sube +4 m/s por escalón hasta su tope:
- `Car`, `SUV`, `Hummer`, `Camaro`, `Prime`: `0m, 2000m, 5000m, 8000m, 11000m, 15000m` (Camaro alcanza tope `68–70` a 11 km).
- `Jeep`: `0m, 3000m, 6000m, 9000m, 12000m, 15000m`.
- `Truck_old` (`Pickup`): `0m, 2000m, 4000m, 7000m, 10000m, 13000m`.
- `SUV_black`: `0m, 2000m, 5000m, 9000m, 13000m` (5 escalones).

### Constantes físicas y geométricas (`CarController`, `CarState`, `CarControllerData`)
- **Carril y límites:** `_roadWidth = 24.0 m`, `k_max_offset_x = 12.0 m`, `k_death_block_x = 11.0 m`.
- **Rotaciones y vuelco:** `k_max_rotation_x = 15°`, `k_max_rotation_y = 60°`, `k_max_rotation_z = 10°`, ángulo de vuelco mortal **`k_death_angle = 75.0°`**.
- **Curvas de 90° (*Swipe to Turn*):** `k_corner_radius = 30.0 m`, `k_corner_width = 100.0 m`, `k_corner_alert_distance = 65.0 m`, `k_corner_start_distance = 50.0 m`, `k_corner_dead_distance = 10.0 m`, `k_corner_max_offset_x = 25.0 m`.
- **Parámetros compartidos (`CarControllerData`):** `motorMax = 10.0`, `brakeMax = 2.16`, `grip = 2100.0` (forward/sideways), `drift = 600.0`, `tractionAxle = AllWheels`, `stabilizerMode = Auto (1.0)`, `esp = False (0.4)`, `antiRollFront = 8000.0` (bias `0.35`), `antiRollRear = 6000.0` (bias `0.25`), `frictionDrag = 500.0`, `rollingFrictionSlip = 0.05`, `maxCollisionReboundAngle = 8.0°`, `maxCollisionReboundDistance = 2.0 m`, `nitrogenCameraDistance = 26.0 m` (`20.0 m` en Hummer), `k_NOS_rush_speed = 300` (Headstart), `k_slowdown_time = 3.0 s`, `k_shake_time = 0.5 s`.
- **Anclajes de mutantes (`CarStateData`):** 4 slots (`MonsterSlotLF`, `MonsterSlotLB`, `MonsterSlotRF`, `MonsterSlotRB`) + 3 niveles de humo de daño (`CarBrokenSmokeData`).

---

## 3. Tipos de Mutantes (18 Definiciones / 3 Arquetipos Activos)

### Arquetipo 1 — Jumper (`type=Jumper`, `atk=Drag`)
Saltan sobre los 4 slots del vehículo y aplican fuerza de arrastre/inclinación (`DragAttackInfoData`, `_attackForce = 100.0`) hasta alcanzar `k_death_angle = 75°` ("Flipped over!"):
- Escalones `_attackComboList` (`DragAttackInfoData`):
  - `lv1`: `[1.5, 2.0, 2.5, 3.0, 3.5, 4.0, 9.0]`
  - `lv2`: `[1.5, 2.0, 2.5, 3.0, 3.5, 9.0]`
  - `lv3`: `[2.0, 2.5, 3.0, 4.0, 5.0, 9.0]`
- Se expulsan **raspándolos** contra obstáculos/bordes (`Scrape off mutants!`), disparando con `Driver Weapon`, o activando `Nitro`/`Shock`.

### Arquetipo 2 — Claw / Heavy (`type=ThickArmor`, `atk=Pound`)
Se aferran al vehículo y golpean directamente la armadura (`damage = 1.0 HP` cada `3.5 s` en lv1 o `3.0 s` en lv2/lv3) ("The Claw strikes!"). Las variantes `_R` regeneran vida tras `1.0 s`.

### Arquetipo 3 — Bomber (`type=Explosion`, `atk=Explosive`)
No saltan (`jumpDist = 0`), caminan/corren lento (`walk = 3.0`, `run = 10.0 m/s`) y detonan al contacto con el vehículo ("Bombers explode on impact!"). `BigBombMutant_lv1` (escala `2.0`) inflige daño `999999` (muerte instantánea).

### Tabla completa de los 18 `MutantData`

| Asset | Nombre UI | Tipo / Ataque | HP | Daño | Masa | Walk / Run / Jump (m/s) | JumpDist / Alarm (m) | AtkInt (s) | Regen HP/s (Delay) | Escala | Energía | Loot |
|---|---|---|---:|---:|---:|---|---:|---:|---|---:|---:|---|
| `WanderMutant` | `MutantBlood` | Jumper / Drag | 30 | 200 | 100 | 1.0 / 20.0 / 40.0 | 120 / -1 | 3.00 | No | 1.2 | 1 | `Kill_goldloot_1` (1 SC) |
| `LuckyMutant` | `LuckyMutant` | Jumper / Drag | 30 | 200 | 100 | 1.0 / 20.0 / 40.0 | 120 / -1 | 3.00 | No | 1.2 | 1 | `Kill_goldloot_1` (1 SC) |
| `Mutant_lv1` | `Jumper_lv1` | Jumper / Drag | 50 | 0 | 100 | 3.0 / 20.0 / 40.0 | 120 / 80 | 0.00 | No | 1.2 | 2 | `Kill_goldloot_1` (1 SC) |
| `Mutant_lv2` | `Jumper_lv2` | Jumper / Drag | 100 | 0 | 150 | 3.0 / 25.0 / 50.0 | 130 / 80 | 0.00 | No | 1.3 | 2 | `Kill_goldloot_2` (2 SC) |
| `Mutant_lv3` | `Jumper_lv3` | Jumper / Drag | 150 | 200 | 200 | 3.0 / 30.0 / 60.0 | 130 / 80 | 0.01 | No | 1.4 | 2 | `Kill_goldloot_3` (3 SC) |
| `Mutant_R_lv1` | `Jumper_R_lv1` | Jumper / Drag | 50 | 200 | 100 | 3.0 / 20.0 / 40.0 | 120 / 60 | 0.01 | **Sí: 10/s (1.0s)** | 1.2 | 2 | `Kill_goldloot_1` (1 SC) |
| `Mutant_R_lv2` | `Jumper_R_lv2` | Jumper / Drag | 100 | 200 | 150 | 3.0 / 25.0 / 50.0 | 130 / 80 | 0.01 | **Sí: 15/s (1.0s)** | 1.3 | 2 | `Kill_goldloot_2` (2 SC) |
| `Mutant_R_lv3` | `Jumper_R_lv3` | Jumper / Drag | 150 | 200 | 200 | 3.0 / 30.0 / 60.0 | 130 / 80 | 0.01 | **Sí: 20/s (0.0s)** | 1.4 | 2 | `Kill_goldloot_3` (3 SC) |
| `BigMutant_lv1` | `Claw_lv1` | ThickArmor / Pound | 90 | 1 | 200 | 3.0 / 15.0 / 50.0 | 100 / 80 | 3.50 | No | 1.2 | 2 | `Kill_goldloot_1` (1 SC) |
| `BigMutant_lv2` | `Claw_lv2` | ThickArmor / Pound | 150 | 1 | 250 | 3.0 / 20.0 / 55.0 | 110 / 90 | 3.00 | No | 1.3 | 2 | `Kill_goldloot_2` (2 SC) |
| `BigMutant_lv3` | `Claw_lv3` | ThickArmor / Pound | 220 | 1 | 300 | 3.0 / 25.0 / 60.0 | 120 / 100 | 3.00 | No | 1.4 | 2 | `Kill_goldloot_3` (3 SC) |
| `BigMutant_R_lv1` | `Claw_R_lv1` | ThickArmor / Pound | 90 | 1 | 200 | 2.5 / 15.0 / 50.0 | 100 / 80 | 3.50 | **Sí: 20/s (1.0s)** | 1.2 | 2 | `Kill_goldloot_1` (1 SC) |
| `BigMutant_R_lv2` | `Claw_R_lv2` | ThickArmor / Pound | 150 | 1 | 250 | 3.0 / 20.0 / 55.0 | 110 / 90 | 3.00 | **Sí: 25/s (1.0s)** | 1.3 | 2 | `Kill_goldloot_2` (2 SC) |
| `BigMutant_R_lv3` | `Claw_R_lv3` | ThickArmor / Pound | 220 | 1 | 300 | 3.0 / 25.0 / 60.0 | 120 / 100 | 3.00 | **Sí: 30/s (1.0s)** | 1.4 | 2 | `Kill_goldloot_3` (3 SC) |
| `BombMutant_lv1` | `BombMutant_lv1` | Explosion / Explosive | 60 | 1 | 300 | 3.0 / 10.0 / 0.01 | 0 / 70 | 0.01 | No | 1.2 | 2 | `Kill_goldloot_1` (1 SC) |
| `BombMutant_lv2` | `BombMutant_lv2` | Explosion / Explosive | 100 | 1 | 400 | 3.0 / 10.0 / 0.01 | 0 / 70 | 0.01 | No | 1.3 | 2 | `Kill_goldloot_2` (2 SC) |
| `BombMutant_lv3` | `BombMutant_lv3` | Explosion / Explosive | 150 | 1 | 500 | 3.0 / 10.0 / 0.01 | 0 / 70 | 0.01 | No | 1.4 | 2 | `Kill_goldloot_3` (3 SC) |
| `BigBombMutant_lv1` | `BigBombMutant_lv1` | Explosion / Explosive | 150 | **999999** | 300 | 3.0 / 10.0 / 0.01 | 0 / 70 | 0.01 | No (`expForce=true`) | **2.0** | 2 | `Kill_goldloot_1` (1 SC) |

- **Estados y pool (`MutantLevelData`, `Mutant+EState`):** Pool fijo de `_mutantsSize = 20` mutantes, `_fragmentDeathSpeed = 52.0 m/s`, `_perfectLengthTime = 0.5 s`. 13 estados (`Idle, Ready, Jump, Hang, AttackReady, AttackAtcion, Hurt, Die, Weak, Alert, Patrol, Dash, ThrownOut`) y 9 tipos de daño (`Shoot, Obstacle, Fall, Collide, Bomb, BombMyself, Shock, Strike, ThrownOut`).
- **Tipos declarados pero inactivos en v1.1.2:** `MutantTypes` enumera `BodyWorm`, `Titan`, `InvaderBug` y existe `HelicopterAI`, pero `AircraftLevelData_00` está vacío y no existen `MutantData` para ellos.

---

## 4. Power-Ups, Armas, Medidor de Energía y Consumibles

### Medidor de Energía y Ruleta de Power-Ups (`HUDManagerData` + `ComboData`)
- **Llenado del medidor:** cada mutante otorga `+1` o `+2` de energía, la distancia aporta `_energyPerHundred = 1.0`, y las rachas (`ComboData`) tienen `_comboTimeInterval = 2.0 s` (`_rewardFactor = 1.0`). `Camaro` posee buff permanente `1.5×` velocidad de llenado.
- **Umbrales sucesivos en una carrera (`_energyMax`):** `[60, 90, 100, 110, 110, 110, 110, 110, 110, 110]`.
- **Pesos de la ruleta (`_luckyRouletteChanceList`):** `Shock` **25%**, `InCarWeapon` **20%**, `OnCarWeapon` **20%**, `NitroBox` **15%**, `MoneyBag` **10%**, `RepairKit` **0%** (se entrega de forma determinista cada `[10, 9, 8, 7, 6, 5]` activaciones según nivel de `ItemRepairKitUpdate`).
- **Spawns garantizados en carretera (`CollectiblesLevelData_01`):**
  - `claw_vally` (4,800–6,000 m, c/500 m): `Shock` (100%).
  - `claw_reward_goldbag` (6,100–6,500 m, c/400 m): `MoneyBag` (100%).
  - `Bomb` (7,500–8,600 m, c/500 m): `OnCarWeapon` (100%).

### Árbol 1 — Driver Weapon (`InCarWeapon`, elimina mutantes colgados; `aimRng=200`, `angle=50°`)

| Nivel | Asset | Descripción UI | RPM | Cargador / Munición | Daño/Impacto | Recarga (s) | Costo Base | Costo `dynamic_store` |
|---:|---|---|---:|---:|---:|---:|---:|---:|
| 1 | `pistol` | Pistol (base) | 150 | 20 / 20 | 10 | 2.0 | Inicial | Inicial |
| 2 | `pistol2` | Medium caliber pistol | 150 | 24 / 24 | 13 | 2.0 | 200 SC | **400 SC** |
| 3 | `Riotgun` | High caliber / Twin pistols | 150 | 24 / 24 | 20 | 2.0 | 500 SC | **1,000 SC** |
| 4 | `Riotgun2` | Shotgun | 150 | 26 / 26 | 30 | 2.0 | 2,000 SC | **4,000 SC** |
| 5 | `shortgun` | Dbl Barrel Shotgun | 110 | 20 / 20 | 50 | 4.0 | 5,000 SC | **12,500 SC** |
| 6 | `shortgun2` | Fully upgraded | 110 | 20 / 20 | 75 | 4.0 | 20,000 SC | **25,000 SC** |

### Árbol 2 — Turret (`OnCarWeapon`, torreta frontal automática; `angle=25°`, proyectil `BulletData_01..06` a `650 m/s`, `life=0.5 s`)

| Nivel | Asset | Descripción UI | RPM | Cargador / Munición | Daño/Impacto | Recarga (s) | Rango (m) | Costo Base | Costo `dynamic_store` |
|---:|---|---|---:|---:|---:|---:|---:|---:|---:|
| 1 | `machinegun_01` | Light MG (base) | 360 | 55 / 55 | 12 | 3.0 | 70 | Inicial | Inicial |
| 2 | `machinegun_02` | Light machine gun II | 360 | 60 / 60 | 15 | 3.0 | 70 | 200 SC | **400 SC** |
| 3 | `machinegun_03` | Twin machine gun | 320 | 110 / 110 | 11 | 3.0 | 70 | 500 SC | **1,000 SC** |
| 4 | `machinegun_04` | Twin machine gun II | 320 | 120 / 120 | 15 | 3.0 | 70 | 2,000 SC | **4,000 SC** |
| 5 | `machinegun_05` | Gatling gun | 420 | 70 / 70 | 45 | 2.0 | 75 | 5,000 SC | **12,500 SC** |
| 6 | `machinegun_06` | Heavy gatling gun | 420 | 70 / 70 | 75 | 2.0 | 70 | 20,000 SC | **25,000 SC** |

### Árboles 3 a 6 — Power-Ups Pasivos/Activos (`Nitrogen`, `Shock`, `Coin Bag`, `Repair Kit`)

| Árbol | Nivel 1 (Base) | Nivel 2 | Nivel 3 | Nivel 4 | Nivel 5 | Nivel 6 | Costos Base (Lv2..6) | Costos `dynamic_store` |
|---|---|---|---|---|---|---|---|---|
| **Nitro Boost** (`NitrogenData`) | 140 E (7.0s) ×1.0, rec 80 | 160 E (8.0s) ×1.1, rec 90 | 180 E (9.0s) ×1.1, rec 100 | 200 E (10.0s) ×1.2, rec 110 | 220 E (11.0s) ×1.2, rec 120 | 250 E (12.5s) ×1.2, rec 130 | 200 / 500 / 2k / 5k / 20k SC | **300 / 800 / 3k / 10k / 20k SC** |
| **Shock** (`ShockData`, pulso 0.4s) | 9 dmg, 4.0s | 10 dmg, 5.5s | 10 dmg, 5.5s* *(bug)* | 12 dmg, 6.5s | 18 dmg, 8.5s | 22 dmg, 10.0s | 200 / 500 / 2k / 5k / 20k SC | **300 / 800 / 3k / 10k / 20k SC** |
| **Coin Bag** (`ItemSCBagUpdate`) | +50 SC | +200 SC | +300 SC | +400 SC | +500 SC | +600 SC | 1k / 2.5k / 5k / 7.5k / 10k SC | **20 / 40 / 75 / 125 / 200 HC** |
| **Repair Kit** (`RepairData`, +1 HP / 1s) | c/10 activ. | c/9 activ. | c/8 activ. | c/7 activ. | c/6 activ. | c/5 activ. | 1k / 2.5k / 5k / 10k / 20k SC | **20 / 40 / 75 / 125 / 200 HC** |

> *Nota sobre Shock:* En `ItemShock._data` del APK original, los niveles 2 y 3 apuntan ambos a `ShockData_2`, `ShockData_4` no existe y el nivel 4 salta a `ShockData_3`. Nitro Boost (`expend=20/s`, `cooldown=0.1s`) destruye obstáculos y aturde mutantes colgados.

### Consumibles e Ítems Especiales
- **Headstart** (`ItemSuperNitrogen`): avanza `1.5` millas (`k_NOS_rush_speed = 300`). Precio: 1,000 SC (`dynamic_store`: **1,000 SC**).
- **Super Headstart** (`ItemSuperNitrogen_long`): avanza `3.0` millas. Precio base: 3,000 SC (`dynamic_store`: **5,000 SC**).
- **Super Bomb** (`ItmeSuperShock` → `SuperShockData`): `1,200` daño, radio `100.0 m`, duración `1.0 s`, limpia todos los mutantes y obstáculos en pantalla. Pack ×5: base 600 SC (`dynamic_store`: **15 HC**).
- **Revive** (`ItemRevive` + `ReviveData`): cuenta atrás de `9 s`; sin ítem cuesta `[100, 250, 1000]` SC escalonados; pack ×3 en tienda: base 2,800 SC (`dynamic_store`: **15 HC**).
- **Bounty Hunter** (`item_buffer_sc_3x`): 3× monedas por kills durante una carrera. Base 2,000 SC (`dynamic_store`: **7 HC**).
- **Coin Doubler** (`item_buffer_sc_2x_permanent`): 2× monedas por kills permanente. Precio: **200 HC**.

---

## 5. Zonas, Carretera Procedural, Obstáculos y Curva de Dificultad

### Biomas y Secuencia de Pista (`level_01` + `TrackPatternLoop`)
- **2 Biomas (`EnumSceneryTypes`):** `City` (`track_pattern_01_1..6` + intersecciones `track_pattern_corner_L/R/T`) y `Desert` (`track_pattern_02_1..6`, `Desert_01..05`, sin giros 90°), conectados por `city_desert` y `desert_city`.
- **Atmósfera y superficie:** Niebla lineal (`200.0 m – 350.0 m`, RGBA `0.5608, 0.5961, 0.6706, 1.0`), `RoadSurfaceData = Asphalt` (factores `1.0`).
- **Secuencia de `level_01`:**
  1. `startGround` (3 mutantes iniciales: 2× `Mutant_lv1` + 1× `BigMutant_lv1`).
  2. `level_00_track_01` (Ciudad, 1 loop, giro c/6 chunks, L/R 50%/50%).
  3. `level_00_track_02` (Ciudad, 1 loop, giro c/3 chunks, L/R 50%/50%).
  4. `level_01_track_01` (Ciudad, 2 loops de 10 chunks, giro c/3–4, L/R 30%/30%).
  5. `level_02_track_op` → `level_02_track_01` (Desierto, 2 loops, sin giros) → `level_02_track_ed`.
  6. `level_01_track_02` (Ciudad, 1 loop de 16 chunks, giro c/3, L/R 30%/30%).
  7. Segundo bloque Desierto (`op` → `01` ×2 → `ed`).
  8. `level_01_track_02_endless` (Ciudad infinita, `_loopCount = 0`, giro c/3, L/R 30%/30%).

### Segmentos de Obstáculos (`PatternLoop` + `GameConfiguration`)
- **Proficiencia del jugador (`GameConfiguration`):** `Beginner = 3.0 mi`, `Experienced = 6.0 mi`, `Expert > 6.0 mi`.
- **Progresión de segmentos en `level_01`:** `level_01_segment_00` (`obs_easy_guide_01..06`) → `level_00_segment_02` (con tramos `blank` y primeros `normal`) → `level_01_segment_01` → `level_01_segment_00_expert` → `level_01_segment_03` (`normal` + `hard_01`) → `level_01_segment_04` → `level_01_segment_07` → `level_01_segment_05` → `level_01_segment_06` (bucle infinito `_loopCount=0` con `easy`, `normal`, `hard` y `obstacle_veryhard_02`), más respaldo `level_01_obstacle_backup_01`.

### Curva de Oleadas de Mutantes (`MutantLevelData`)
Además de `SpecialLevelData` (`LuckyMutant` a `50m`, `800m`, `3000m`, `4300m` y `9700m`), el spawner avanza por **13 tiers de distancia**:

| Tier | Distancia Inicio (m) | Intervalo Spawn (m) | Decrecimiento | AtkInt (s) | Composición de Oleada |
|---|---:|---|---:|---:|---|
| `0-1` | 200 | 50 – 60 | -1.0 | 4.0 | 100% `WanderMutant` |
| `1-2` | 1,600 | 75 – 80 | -1.0 | 4.0 | 35% `WanderMutant`, 65% `Mutant_lv1` |
| `2-3` | 3,200 | 70 – 75 | -1.0 | 4.0 | 10% `WanderMutant`, 60% `Mutant_lv1`, 30% `Mutant_lv2` |
| `3-4` | 4,800 | 55 – 59 | -1.0 | 5.0 | 70% `BigMutant_lv1`, 30% `BigMutant_lv2` *(Claw Valley)* |
| `4-5` | 6,100 | 70 – 75 | -1.0 | 4.0 | 10% `WanderMutant`, 80% `Mutant_lv2`, 10% `BombMutant_lv1` |
| `Bomb` | 8,000 | 40 – 50 | -1.0 | 4.0 | 80% `BombMutant_lv1`, 20% `BigBombMutant_lv1` |
| `6-7` | 9,000 | 65 – 70 | -1.0 | 4.0 | 10% `WanderMutant`, 45% `Mutant_lv2`, 35% `BigMutant_lv1`, 10% `BombMutant_lv1` |
| `7-8` | 11,200 | 65 – 70 | -1.0 | 5.0 | 20% `Mutant_lv2`, 25% `Mutant_R_lv1`, 30% `BigMutant_lv2`, 15% `BombMutant_lv2`, 10% `BigBombMutant_lv1` |
| `8-9` | 12,800 | 60 – 65 | -0.4 | 5.0 | 20% `Mutant_lv3`, 25% `Mutant_R_lv1`, 20% `BigMutant_lv2`, 10% `BigMutant_R_lv1`, 15% `BombMutant_lv2`, 10% `BigBombMutant_lv1` |
| `9-10` | 14,400 | 60 – 65 | -0.4 | 5.0 | 15% `Mutant_lv3`, 20% `Mutant_R_lv2`, 20% `BigMutant_lv2`, 15% `BigMutant_R_lv1`, 20% `BombMutant_lv2`, 10% `BigBombMutant_lv1` |
| `10-11` | 16,000 | 55 – 60 | -0.4 | 5.0 | 20% `Mutant_lv3`, 20% `Mutant_R_lv2`, 15% `BigMutant_lv3`, 15% `BigMutant_R_lv2`, 20% `BombMutant_lv2`, 10% `BigBombMutant_lv1` |
| `11-12` | 17,600 | 55 – 60 | -0.4 | 5.0 | 20% `Mutant_lv3`, 20% `Mutant_R_lv3`, 20% `BigMutant_lv3`, 20% `BigMutant_R_lv2`, 20% `BombMutant_lv3` |
| `12-` | 19,300+ | 50 – 55 | -0.4 | 5.0 | 30% `Mutant_R_lv3`, 20% `BigMutant_lv3`, 20% `BigMutant_R_lv3`, 30% `BombMutant_lv3` |

---

## 6. Economía, Monedas, Misiones y Cofres

### Monedas y Recompensas
- **Soft Currency (`SC` — Coins/Gold):**
  - Eliminación de mutantes (`Kill_goldloot_1/2/3`): `1`, `2` o `3 SC`.
  - Bonos `PERFECT` (`LevelData`): `ScratchMutant = 1 SC`, `Drift = 2 SC`, `BreakAttack = 3 SC`, `MissExplosion = 3 SC`. (`_rewardSCPerMetre = 0.0`, no paga por metro).
  - Bolsas de monedas (`ItemSCBagUpdate`): `50` a `600 SC`.
  - Cofres de misiones: `100–500 SC`.
- **Hard Currency (`HC` — Glu Credits):** Gestionada por `libgwallet.so`; obtenida por IAP (`CurrencyData06/07/08`: `110/$4.99`, `260/$9.99`, `640/$19.99`), micro-drops de cofres (`1–3 HC`), Tapjoy y Rating (`+5 HC`).
- **Estrellas / Rango:** Otorgadas por misiones; desbloquean vehículos (`0, 25, 75, 150, 500, 1000` estrellas).
- **IAP y Bundles del original (a eliminar en Remaster):** 5 packs SC (`3k, 15k, 40k, 100k, 250k`), 3 packs HC, 4 tiers VIP ocultos (`Bronze..Platinum`) y 5 `UserBundle` (`Quick Start`, `Survivor Package`, `Rugged Wheels`, `The Power Pack`, `The Exterminator`).

### Misiones (61) y Cofres (`ChestData`)
- **`TaskFeaturedDataList` (25):** objetivos en una sola carrera (11 easy, 10 normal, 4 hard; ej. millas sin atropellar/raspar/combo, near misses de bomber, perfect stops de Claw).
- **`TaskDataList` (29):** objetivos acumulativos (distancia, giros, causas de muerte, raspados limpios, uso de consumibles/power-ups, kills).
- **`TaskPurchaseDataList` (7):** progresión de tienda (subir power-ups y poseer coches).
- **Cofres de recompensa (`ChestData` + `ChestRewardData`):**
  - `bronze_chest`: `100–250 SC` (20%), `1 HC` (5%), `MileBoost 1.5` (20%), `SuperBomb ×1` (20%), `FastMeterFill` (20%), `ReviveNow` (15%).
  - `silver_chest`: 50% pool bronce / 50% pool intermedio (`250–500 SC`, `2 HC`, `WeaponDamage ×1.5`, `SC ×2`, `SuperBomb ×2`).
  - `gold_chest`: 50% pool intermedio / 50% pool alto (`3 HC`, `WeaponDamage ×2.0`, `SC ×3`, `MileBoost 3.0`, `FastMeterFill`, `ReviveNow`).

> **Directriz para `SPEC-004`:** Eliminar por completo `HC`, IAP, `GWallet`, VIP y Bundles; reconvertir precios de vehículos (Jeep, SUV_black, Prime), Coin Bag, Repair Kit, Bounty Hunter, Super Bomb y Revive a una economía **100% offline** basada en SC + Estrellas.

---

## 7. Flujo de Pantallas, Tutoriales y Audio

### Escenas Unity y Estados (`Game+GameState`)
- **3 Escenas:** `entryPoint` (bootstrap de 20 managers), `combatScene` (menú principal + carrera + HUD + overlays), `emptyScene` (limpieza/transición).

```mermaid
flowchart TD
    Boot["entryPoint (20 Managers)"] --> Intro["GS_Intro / Logo Anim"]
    Intro --> MainMenu["GS_MainMenu (MainMenuManager)"]
    MainMenu -->|"Play"| PlayInit["GS_PlayInit -> GS_Ready"]
    MainMenu -->|"Store"| Store["StoreController (Vehicles / Power-ups / Items / Bundles / Bank)"]
    MainMenu -->|"Missions"| Missions["InGameTaskUI (Current / Completed)"]
    MainMenu -->|"Options"| Options["OptionMenu (Sound / Notifications)"]
    MainMenu -->|"LeaderBoard"| LB["GameCenter / LeaderBoard"]
    Store --> MainMenu
    Missions --> MainMenu
    Options --> MainMenu
    LB --> MainMenu
    PlayInit --> Play["GS_Play (HUD + InGameTaskUI + Tutorials)"]
    Play <-->|"Pause"| Pause["PauseOverlay (Resume / Options / Garage / Main Menu)"]
    Play -->|"Muerte"| Lose["GS_Lose -> GS_Revive (ReviveMenu 9s)"]
    Lose -->|"Revive"| Play
    Lose -->|"Cancel / Timeout"| Result["ResultMenu + NewUnlockPanel (Chests / Recommend)"]
    Result -->|"Play Again"| PlayInit
    Result -->|"Store"| Store
    Result -->|"Main Menu"| MainMenu
```

### Tutoriales In-Game (`TutorialDataList`, 9 disparadores)
1. `tilt` (`0.1 mi`, no pausa): `"Tilt"`.
2. `jumper` (1.ª adhesión `Jumper`, pausa, tap): `"Don't get tipped over!"`.
3. `scrape` (2.ª adhesión `Jumper`, `0.2 mi`, pausa, tap): `"Scrape off mutants!"`.
4. `meter` (`0.25 mi`, no pausa): `"Fill for power-ups"`.
5. `left turn` / `right turn` (1.ª intersección, pausa, swipe L/R): `"Swipe to Turn"`.
6. `power up` (`200 m` antes, no pausa): `"Pick up power-ups!"`.
7. `claw` (1.ª adhesión `ThickArmor`, pausa, tap): `"Beware the claw!"`.
8. `bomb` (`50 m` antes de `Explosion`, pausa, tap): `"Don't hit Bombers!"`.

### Inventario de Audio
- **Música (`assets/*.mp3`, 7 pistas):** `m_trailer_launch.mp3`, `m_menu_map.mp3`, `m_gameplay1.mp3`, `m_gameplay2.mp3`, `m_gameplay3.mp3`, `m_gameplay4.mp3`, `m_result.mp3`.
- **SFX (`assets/Bundles/sfx_*`, 53 clips):** `sfx_player` (12), `sfx_ui` (12), `sfx_voice` (10), `sfx_voice/clear` (8), `sfx_enemy` (5), `sfx_powerup` (3), `sfx_weapon` (3).

---

## 8. Separación de Datos: Texto Plano vs. Serializado vs. Binarios Nativos (`.so`)

| Categoría | Ubicación / Formato en APK | Contenido Real | Implicación para `SPEC-001` |
|---|---|---|---|
| **Texto plano** | `assets/config.xml`, `burstly.properties`, `version.properties`, `adview.html`, `adview.js`, `mmbridge.js`, `ad_resources/raw/version.json`, `bin/Data/settings.xml` | Únicamente configuración de SDKs de anuncios (Burstly, Amazon, Millennial) y banderas GLES2 de arranque Unity. **0 parámetros de jugabilidad.** | No reutilizable (se descarta publicidad y GLES2). |
| **Binarios serializados legibles** | `assets/Bundles/0167bbf5`, `assets/Bundles/636117b2` (`UnityWeb` LZMA) y `assets/bin/Data/Managed/Assembly-CSharp*.dll` (`.NET`) | El **100% de tablas de diseño y balance** documentadas en las secciones 2–7 de este documento + enums y constantes `CarController`/`CarState`/`Game`. | Se traduce limpiamente a JSON / `.tres` en `src/data/` bajo política *Clean-Room*. |
| **Dependiente de binarios nativos (`.so`)** | `libunity.so` (Unity 3.5 + PhysX 2.x + HAL sensores Android), `libmono.so`, `libgwallet.so` | Simulación física de suspensión/ruedas/fricción, filtrado de acelerómetro, cámara dinámica y colisionadores de mallas. | **Requiere estimación y calibración de diseño propia en Godot 4 (`SPEC-001`)**. |

### Mecánicas dependientes de `.so` que requieren estimación/calibración en `SPEC-001`
1. **Físicas de conducción y estabilidad (`libunity.so` / PhysX 2.x):** La interacción de `WheelCollider`, suspensión, fricción lateral (`drift=600`, `grip=2100`), `antiRollFront/Rear` y rebotes tras impacto reside en código nativo C++ de PhysX 2.x. En Godot 4 se diseñará un modelo arcade calibrado usando las velocidades (`40–70 m/s`), ancho de vía (`24 m`), límites (`±12 m`) y `k_death_angle = 75°` como cotas objetivo.
2. **Lectura y calibración de acelerómetro (`libunity.so` + Android HAL):** Zona muerta, suavizado/filtro pasa-bajos y curva de sensibilidad para pantallas panorámicas modernas (20:9 / 21:9) deben definirse e implementarse en `InputManager`.
3. **Cámara trasera y *CorneringFollow* (`libunity.so` + prefabs):** FOV, altura, amortiguación y transición de cámara en giros de 90° (salvo `nitrogenCameraDistance = 26 m` / `20 m` y `k_shake_time = 0.5 s`) requieren calibración visual en el prototipo *greybox*.
4. **Geometría exacta de chunks y colisionadores (`150e00de`, `e3f6338a`):** Aunque las secuencias de `TrackPatternLoop` y `PatternLoop` están extraídas, la longitud exacta de cada chunk y las cajas de colisión de cada obstáculo se definirán limpiamente en el generador modular respetando el ancho de vía (`24 m`) y dimensiones del vehículo (`2.4 × 5.15 m`).
5. **Billetera online (`libgwallet.so`):** Se descarta por completo y se sustituye por persistencia local en JSON en `SPEC-004`.
