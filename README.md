# decay-loadstring-client

Roblox `loadstring` scripts for the decayclient UI, served straight from GitHub Raw.

- owner: **Yangkai1545**
- repo: **decay-loadstring-client**
- branch: **main**
- repo เป็น **public** (Raw ต้อง public ถึงจะโหลดได้โดยไม่ต้องมี token)

## ไฟล์ในโปรเจกต์

| ไฟล์ | หน้าที่ |
|---|---|
| `fusion-0.3-bundle.lua` | Fusion **0.3** (`v0.3-beta`, commit `77e6035`) bundle ไฟล์เดียว คืนค่าเป็นตาราง `Fusion` |
| `ui_lib.lua` | UI library บน Fusion 0.3 (Linear / Raycast Precision): B1 sidebar, C1 cards, T1 toggle, S1 slider, O1 accordion, A4/F2, quick search, keybind pill, toasts — คืน `Library` |
| `gamedata.lua` | data layer (อ่านอย่างเดียว): ItemData / LootSettings / structure HP / raid math / inventory counts — คืน `GameData` |
| `main.lua` | client script: Visuals / Combat / Intel / World / Data / Utility, guard `getgenv()`, `Unload()` |
| `bootstrap.lua` | entry point เดียว: ดึง Fusion bundle แล้วโหลด `datafeed.lua` + `gamedata.lua` + `ui_lib.lua` + `main.lua` |

## ฟีเจอร์

**Visuals**
- Player ESP (ชื่อ / ระยะ / HP, RichText, team color, **DOWN** เมื่อ wounded)
- Player Outline (Highlight: outline อย่างเดียว, AlwaysOnTop, เฉพาะ player)
- Sleeper ESP / Body Bag ESP / Loot ESP (crate, barrel, supply drop)
- **Held item model**: โมเดล 3D ของไอเทมที่ผู้เล่นถืออยู่ (Replication.Tools / SkinTemplates) ลอยเหนือหัว — AWP / MP5 / C4 / Dynamite ฯลฯ
- **Fullbright (persistent)**: ลบ Atmosphere, ปิด `TimeChanger`, บังคับ Brightness/Ambient/Fog/ClockTime ทุก 0.5 วิ + ตาม property change — กันเกมปรับแสงอัตโนมัติทับ
- **Line of sight rays (enemies)**: เส้น neon จากหัวเราถึงหัวศัตรู — เขียว = เห็นโล่ง, แดง + ชื่อ blocker = มีอะไรบัง (raycast จริง, อัปเดต 5 Hz)
- **ESP text size** slider (7–14px, default 9) และ **ESP distance** slider (100–3000m, default 600) — มีผลกับ player/world/object/held model/LOS

**Combat**
- Aimbot (FOV, smoothing, team check, visible check ผ่าน raycast)
- Aim part (Head / UpperTorso / LowerTorso / HumanoidRootPart)
- FOV circle
- **Skip wounded** (ไม่ล็อกเป้าคนที่ downed)
- **Steady aim**: ศูนย์ sway/breath/viewmodel + scope sway + recoil multiplier + ปิด `HeadBob` ใน character + ล็อก `Humanoid.CameraOffset` ทุกเฟรม (นิ่งสนิทตอนถือ/เล็ง/เดิน)
- **Target priority**: Crosshair / Lowest HP / Closest
- แก้ team check: `CustomTeam.Value == 0` = ไม่มีทีม (เดิมนับเป็นทีมเดียวกัน ทำให้ไม่ยิงคน solo)

**Intel**
- Radar (self-centred, หันตามกล้อง, เห็นเพื่อน/ศัตรู/supply drop/locked crate/**patrol heli**)
- Players HUD (ชื่อ, T#/solo, ระยะ, DOWN, จำนวน blueprint)
- Survival HUD (Health, Hunger, Water, Bleeding, PlayTime, Strikes)
- Trackers (Supply Drop, Heli Crash, **Patrol Heli สด + heading**, Locked Crate + timer/ตำแหน่ง)
- Nearest Base scan 2.0: owner/auth, **Health / TC range / upkeep left / upkeep rate / structures แยกวัสดุ / auto turret (TurretState) / traps / doors locked / decaying**

**Items (แท็บใหม่)**
- เลือก target ผู้เล่นจากรายการ (คลิกแถว) → เห็นไอเทมที่ตรวจได้เป็น **slot grid** แบบ inventory
- ไอคอนจาก `ItemData.Image`, ชื่อใต้ช่อง, **สีขอบตามอันตราย**: แดง = ระเบิด (C4/Dynamite/Rocket), ม่วง = ปืน, เทา = ammo/tool
- คลิก slot → โมเดล 3D + สถิติ (type/damage/explosion/magazine/source)
- รวมทุกแหล่งที่ replicate: held, skin, crafting queue, research, Using/DamagedBy

**Inventory (แท็บใหม่)**
- **Sort inventory**: slot grid ของไอเทมที่ถือ (Inventory/Hotbar/Backpack/Armor) เรียงได้จริงใน UI — segmented bar `A-Z | Z-A | Amt↓ | Amt↑ | Type` (คลิกครั้งเดียว ไม่ต้องเปิด accordion)
- **Sort storage**: เลือกเปิด storage (จาก `PlayerGui.StorageViews`) แล้วเรียง slot ด้วย segmented bar เดียวกัน + แสดงจำนวน/ไอเทม
- คลิก slot ดูโมเดล 3D + ข้อมูลไอเทม (slot ที่เลือกมี ✓ + ขอบ accent)
- หมายเหตุ: การเรียงเป็น**มุมมอง client** ไม่ได้ย้าย slot จริงในเกม (ไม่ยิง remote; ของจริงเป็น server-side)

**Resources (แท็บใหม่)**
- รายชื่อ resource ทุกชนิด (Metal Ore / Stone / Sulfur Ore / Tree / Wood / Cloth / Mushrooms) พร้อมจำนวน, ระยะใกล้สุด, amount รวม
- Resource filter (All / รายชนิด) + Resource ESP + ตาราง node ใกล้สุด (stage/HP/amount)

**Loot (แท็บใหม่)**
- Loot ESP แยกจาก resource: กล่อง/ถัง/supply drop + ของที่ตกอยู่บนพื้น (อ่าน `ItemName/Amount` จากโมเดลใน Workspace)
- **Pick items to find (multi-select)**: slot grid ของไอเทมทุกอย่างที่อยู่ใน loot table — คลิกเลือกได้หลายไอเทมพร้อมกัน, มี **ช่องค้นหา**, **Select all shown items** และ Clear
- Containers nearby: แสดงเฉพาะชนิดที่ loot table มีไอเทมที่เลือก (อย่างน้อย 1), คลิกเพื่อดู **loot table** (item/โอกาส/จำนวน) พร้อมไฮไลต์ไอเทมที่เลือก

**Raid (แท็บใหม่)**
- **Base Claim ESP (range + materials)**: label เหนือฐานทุกหลัง — `Base #id · 120m · HQM2 M5 S3 W10 · 3c · HP…` (สีตาม target/locked/decaying)
- **Base filter (multi-chip)**: HQM / Metal / Stone / Wood / Crates — แสดงฐานที่มีอย่างน้อย 1 อย่าง (หรือ Require all) + Clear
- **Base claims เป็น scroll cards**: การ์ดละฐาน (ไอคอน + ชื่อ + วัสดุ + ระยะ + สถานะ) — **hover ดูรายละเอียด + โมเดล 3D**, คลิกเพื่อตั้ง target
- **Boxes in map เป็น scroll cards**: สแกน**กล่อง/ถัง/storage/loot container/ของตกพื้นทั้งแมพ** (ใกล้สุดก่อน, แสดง 80 ใบแรกพร้อมจำนวนทั้งหมด) — hover ดูของข้างใน/ loot table + โมเดล 3D
- **Target base**: คลิกการ์ด → การ์ด highlight + ESP `★ TARGET` + **beam จากตัวเราไปฐาน**; ปุ่ม Next nearest / Clear target
- **Raid ESP (all storage / loot in map)**: highlight **ทุกกล่อง/ถัง/storage/dropped item ทั้งแมพ** (ไม่จำกัดฐาน) — label บอกชื่อ, จำนวน slot, จำนวนของที่รู้, `★` เมื่อตรงไอเทมที่เลือก
- **Items to find (multi-select)**: เลือกได้หลายไอเทม (รวมของที่เคยเปิดใน storage) + **ช่องค้นหา**, **Select all shown raid items**, Clear — ใช้ร่วมกับ Loot/Raid ESP และตัวกรองการ์ด
- Base claim contents: Health, จำนวนโครงสร้างแยกวัสดุ (Wood/Stone/Metal/HQM), upkeep left/day, security, TC range, turrets/traps/doors, **raid cost รวม (C4/Rockets/Dynamite)** และสถานะ decaying
- Storage boxes ใน TC: Wooden Crate / Furnace / Large Furnace / Campfire / Sleeping Bag / Base Claim ฯลฯ
- คลิกกล่อง → **Box contents**: ถ้าเคยเปิดกล่องนั้นแล้วจะอ่านของจริงจาก `PlayerGui.StorageViews` ได้ (ชื่อ + จำนวน); ถ้ายังไม่เคยเปิดจะบอกจำนวน slot และ "contents not replicated"

**World**
- Structure ESP 2.0 (ชื่อ + วัสดุ + HP/max + owner + decay timer + DMG, **อ่าน `Health`/`Upgrade`/`OwnerId`/`DestroyTimer`/`RecentlyDamagedUntil`**) + ตารางจัดกลุ่มตามชนิด/วัสดุ
- Resource ESP (Metal/Stone/Sulfur Ore, Tree, Wood, Cloth, Mushrooms + stage/HP/amount)
- NPC / Animal ESP (Bear, Scientist, Bandit + HP + **corpse HarvestLeft**)
- Vehicle ESP (Boat)

**Data (แท็บใหม่)**
- **Raid calculator**: เลือกวัสดุ (Twig/Wood/Stone/Metal/HQM) → จำนวน C4 / Dynamite / Rocket + ต้นทุน sulfur จากสูตร Gunpowder + จำนวน hit ของเครื่องมือ (soft/hard) จาก `StructureDamage`
- **Item / recipe browser**: filter หมวด + page, คลิกแถวดูสูตร/เวลา/workbench/research/recycle/stats + "Craftable now" จาก inventory จริง (Inventory/Hotbar/BackpackItems) + ส่วนที่ขาด
- **Research tree**: Tier 1/2 จาก `ItemData.TechTree1/2` + ResearchCost + สถานะวิจัยแล้ว (จาก `Player.Blueprints`)
- **Loot database**: โอกาส/จำนวนต่อ container จาก `LootSettings.LootTables`; monuments พร้อม crate/keycard/ระยะ

**Utility**
- Performance pack (ตัด fog / particle / smoke / fire / trail)
- FPS / Ping / Clock overlay
- Dump feed (decayfeed v1) + Data status

ไม่รวม movement (speed/jump/fly) ตามที่ตกลง — เลี่ยง anti-cheat
ทุกอย่างเป็น client-side ไม่มีการยิง remote ของเกม (อ่าน ModuleScript/instance ที่ replicate มาอยู่แล้ว; `ItemData` ถูก require แบบ lazy เมื่อเปิดแท็บ Data ครั้งแรก และใช้ cache เดียวกับเกม)

## URL ที่ใช้ได้ทันที

```
https://raw.githubusercontent.com/Yangkai1545/decay-loadstring-client/main/bootstrap.lua
https://raw.githubusercontent.com/Yangkai1545/decay-loadstring-client/main/ui_lib.lua
https://raw.githubusercontent.com/Yangkai1545/decay-loadstring-client/main/main.lua
https://raw.githubusercontent.com/Yangkai1545/decay-loadstring-client/main/fusion-0.3-bundle.lua
```

## วิธีใช้ใน executor

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Yangkai1545/decay-loadstring-client/main/bootstrap.lua"))()
```

`bootstrap.lua` เซ็ต `getgenv().Fusion` และโหลด `datafeed.lua` / `gamedata.lua` / `ui_lib.lua` / `main.lua` ให้อัตโนมัติ คืนค่า `{ Fusion, UI, Feed, GameData, base, version }`

หรือรัน `main.lua` ตรง ๆ (มันโหลด `ui_lib.lua` จาก Raw เอง):

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Yangkai1545/decay-loadstring-client/main/main.lua"))()
```

ปุ่ม **F2** เปิด/ปิดหน้าต่าง (เปลี่ยนปุ่มได้จาก keybind pill `[ F2 ]` บน header), ปุ่ม `x` มุมขวาบน = `Unload()` เต็มรูปแบบ

## อัปเดตไฟล์

```bash
cd C:\decay\decayclient
git add -A
git commit -m "update: ..."
git push
```

Raw cache อยู่ไม่กี่นาที `bootstrap.lua` / `main.lua` เติม `?cb=<os.time()>` ให้เอง ถ้าดึงตรงให้เติม `?cb=1` ท้าย URL

## หมายเหตุ

- ไอคอนเป็น **Lucide** asset ID (ตรวจทุกตัวผ่าน `thumbnails.roblox.com` แล้ว state = Completed และภาพเป็นสีขาวล้วน จึงย้อมสีด้วย `ImageColor3` ได้): header, ปุ่ม minimize/expand/close, chevron ของ accordion, ปุ่ม slider, tab, ปุ่ม action
- UI ใช้ **Linear / Raycast Precision** ตาม skill `roblox-fusion-linear-ui` (THEME / MOTION / B1 sidebar / C1 cards / T1 / S1 / O1 / A4+F2 / quick search / keybind pill / toast)
- Player ESP / Highlight / held-item model ใช้ **reconcile timer** (1.5s / 2s) ทำให้ผู้เล่นที่เพิ่งเข้า, เกิดใหม่, หรือ stream เข้ามาทีหลังได้ ESP ครบโดยไม่ต้องกด toggle ใหม่
- Steady aim: ศูนย์ `GunSystem.ViewmodelMotion.CONFIG` (bob/breath/look/aim roll), `ItemData.Scope.Sway*`, attributes `ScopeSwayAmount/RecoilMultiplier`, ปิด `HeadBob` (character) และ zero `Humanoid.CameraOffset` ทุก RenderStep — คืนค่าเดิมเมื่อปิด
- Loot/Resources ใช้ root แบบประกอบเฉพาะที่มีจริง (กัน bug `ipairs` หยุดที่ `nil` เมื่อบางโฟลเดอร์ไม่มีในรอบนั้น)
- Fullbright: เกมมี `Players/0268_TimeChanger.luau` ที่ tween `Brightness/Ambient/FogColor` และ `Atmosphere.Density` ทุกครั้งที่เวลา/อากาศเปลี่ยน → ตัว client จึง disable `TimeChanger`, ถอด `Atmosphere`, และ enforce ค่าแสงซ้ำ (property change + 0.5s loop) แล้วคืนค่าทั้งหมดเมื่อปิด
- Fusion 0.3 ถอด `StateObject:get()` ออกแล้ว — โค้ดอ่านค่าผ่าน `Fusion.peek`
- bundle แปลง `require(script.*)` / `require(Package.*)` เป็น `__require("Path")` ทั้งหมด จึงรันได้ใน `loadstring` ที่ `script` เป็น `nil`
- **ยังไม่ได้ทดสอบใน Roblox client จริง** — ที่ทดสอบคือ compile (luau-compile), `gamedata` unit tests, UI smoke (สร้าง window ทุกแท็บ + Data tab + heartbeat + toggle ESP + unload บน mock datamodel) และ decayfeed suite
- Fusion เป็น MIT license — © 2023 Elttob (<https://github.com/Elttob/Fusion>)
- RemoteSpy ไม่ได้อยู่ใน repo นี้แล้ว — แยกไปอยู่ที่ `C:\decay\remotespy\` (เครื่องมือเดี่ยว ใช้ F3 ไม่ชนกับ client)

---

## Data layer (gamedata.lua)

`gamedata.lua` เป็นชั้นข้อมูลอ่านอย่างเดียวสำหรับแท็บ **Data** (โหลดโดย `bootstrap.lua`, expose ที่ `getgenv().DecayGameData`):

| ข้อมูล | ที่มา (ดัมป์ run_20261206_011041, place 97393041934796, 2026-12-06 01:19) |
|---|---|
| Items / recipes / research / explosive stats | `ReplicatedStorage.ItemData` (`scripts/ReplicatedStorage/0110_ItemData.luau`) |
| Loot tables + monuments | `ReplicatedStorage.LootSettings` (`0147_LootSettings.luau`) |
| Structure HP (Twig 25 / Wood 250 / Stone 500 / Metal 1000 / HQM 2000) | `ReplicatedStorage.Structures` (`0163_Structures.luau`) — mirror เป็นตาราง 5 ค่า |
| TC range | Base Claim `System.Top/Bot` (`0164_TC.luau`) |
| Heli / turret / wounded | attributes `HeliActive/HeliPosition/HeliHeading`, `TurretState`, `Wounded` (`0970_HeliMap.luau`, `0198_AutoTurretClient.luau`, `1011_Unified.luau`) |
| Held item models | `ReplicatedStorage.Replication.Tools` + `SkinTemplates` (AWP / MP5 / C4 / Dynamite …) |
| Player loadout | `Player.ServerSettings.ReplicatingTool`, `CraftingQueue.Items`, `Blueprints`, `Skins` (`tree/Players.md`) |
| Inventory counts | `PlayerGui.Inventory` slot `ItemName/Amount` (`0132_LocalInventoryModule.luau`, `0160_SharedInventoryModule.luau`) |

- `ItemData`/`LootSettings` ถูก `require` แบบ lazy เมื่อกด **Load item / loot data** ครั้งแรก และ cache ไว้ — ไม่มีการยิง remote ของเกม (module ใช้ cache เดียวกับที่เกมโหลดตอน boot)
- ถ้าโมดูลโหลดไม่ได้ การ์ดจะขึ้น `ItemData unavailable` แต่ฟีเจอร์อื่นยังทำงาน
- **ข้อจำกัด**: ตาราง HP 5 ค่าอยู่ในโค้ด (mirror จาก `Structures`) — ถ้าเกมอัปเดตค่านี้ต้องแก้ตาม; Inventory อ่านได้เฉพาะของที่ถืออยู่ (ไม่รวม storage ที่ไม่ได้เปิด)
- **Inventory ของผู้เล่นอื่นไม่ถูก replicate** — ฟีเจอร์ Player items จึงรวมทุกอย่างที่ client พิสูจน์ได้: equipped (`ReplicatingTool`), `Using`/`DamagedBy`, คิวคราฟ (`CraftingQueue`), สกินที่มี (`Skins`), วิจัยแล้ว (`Blueprints`) แล้วโชว์เป็นโมเดล 3D จาก `Replication.Tools` / `GunSystem.Models` / `ToolSystem.Tools`; กระเป๋าจริงที่ไม่ได้ถือจะไม่ปรากฏ

### Tests

```powershell
powershell -ExecutionPolicy Bypass -File tests\run_gamedata_test.ps1   # 98 checks
powershell -ExecutionPolicy Bypass -File tests\run_ui_smoke.ps1        # 186 checks (mock datamodel)
powershell -ExecutionPolicy Bypass -File tests\run_feed_test.ps1       # 44 checks
```

---

## Dump feed (decayfeed v1)

The client is also the consumer of the workspace dump bus, so a dump finished by
`remotespy` or `solara-dumper` shows up here instead of going unnoticed.

| File | Role |
|---|---|
| `datafeed.lua` | the bus: publish / rescan / unseen / onChanged, plus `decayfeed/index.tsv` persistence. Exposed as `getgenv().DecayFeed`, loaded by `bootstrap.lua` before `main.lua` |
| `main.lua` | Utility tab: "Dump feed" card (newest first, `+` = unseen), toast (`Window:Notify`) when something new arrives, "Refresh dump feed" and "Mark dump feed seen" buttons |

- also watches its own `decayfeed/index.tsv` every 5 s, so a dump made in an earlier session (or by a PC tool) is reported on the next boot
- without `writefile` the bus still runs in memory for the current session
- test: `powershell -File tests\run_feed_test.ps1` (44 checks, luau CLI, no Roblox needed)
### Where the data comes from

`datafeed.lua` also answers "where is the dump data". `Feed.locate()` walks a
fixed ladder and the Utility tab shows the winner on the **Data:** line
(path, place match, and which files are readable):

1. `getgenv().DECAY_DATA_ROOT` (string or array) — your explicit answer
2. `C:/decay/decay-dump` — absolute, only on executors that allow it
3. `decay-dump` — dataset copied/junctioned into the executor workspace
4. `solara_dump/run_<newest>` — raw dumper output in the workspace
5. nothing found -> the card says `not found` and a notice explains what to do

Read files through the resolved root: `Feed.readData("INDEX.md")`,
`Feed.readData("NAMES.md")`, `Feed.readData("tree/Workspace.md")`.

To point the client at this repo's dataset without copying 6 MB:

```powershell
powershell -File C:\decay\tools\link_dataset.ps1 -Workspace "<executor workspace>"
```