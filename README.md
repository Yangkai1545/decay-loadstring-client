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
| `ui_lib.lua` | UI library บน Fusion 0.3 (scoped): window B2 pill tabs, C3 cards, S1 slider, T1 toggle, O1 accordion, F2, animations — คืน `Library` |
| `main.lua` | client script: Visuals + Combat, guard `getgenv()`, `Unload()` |
| `bootstrap.lua` | entry point เดียว: ดึง Fusion bundle แล้วโหลด `ui_lib.lua` + `main.lua` |

## ฟีเจอร์

**Visuals**
- Player ESP (ชื่อ / ระยะ / HP, RichText, team color)
- Player Outline (Highlight: outline อย่างเดียว, AlwaysOnTop, เฉพาะ player)
- Sleeper ESP / Body Bag ESP / Loot ESP (crate, barrel, supply drop)
- Fullbright

**Combat**
- Aimbot (FOV, smoothing, team check, visible check ผ่าน raycast)
- Aim part (Head / UpperTorso / LowerTorso / HumanoidRootPart)
- FOV circle

**Intel**
- Radar (self-centred, หันตามกล้อง, เห็นเพื่อน/ศัตรู/supply drop/locked crate)
- Team HUD (ชื่อ, leader, alive/down, ระยะ)
- Survival HUD (Health, Hunger, Water, Bleeding, PlayTime, Strikes)
- Trackers (Supply Drop, Heli Crash, Locked Crate + timer/ตำแหน่ง)
- Nearest Base scan (ระยะ, lock, authorized, จำนวน structure, วัสดุที่กำลัง decay)

**World**
- Structure ESP (crate / wall / floor / door / turret / furnace … พร้อมวัสดุ) + ตารางนับตามชนิด
- Resource ESP (Metal/Stone/Sulfur Ore, Tree, Wood, Cloth, Mushrooms + stage/HP/amount)
- NPC / Animal ESP (Bear, Scientist, Bandit + HP)
- Vehicle ESP (Boat)

**Utility**
- Performance pack (ตัด fog / particle / smoke / fire / trail)
- FPS / Ping / Clock overlay
- Item values (อ่าน `ReplicatedStorage.ItemData`)
- Blueprints list (จาก `Player.Blueprints`)

ไม่รวม movement (speed/jump/fly) ตามที่ตกลง — เลี่ยง anti-cheat
ทุกอย่างเป็น client-side ไม่มีการยิง remote ของเกม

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

`bootstrap.lua` เซ็ต `getgenv().Fusion` และโหลด `ui_lib.lua` + `main.lua` ให้อัตโนมัติ คืนค่า `{ Fusion, UI, base, version }`

หรือรัน `main.lua` ตรง ๆ (มันโหลด `ui_lib.lua` จาก Raw เอง):

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Yangkai1545/decay-loadstring-client/main/main.lua"))()
```

ปุ่ม **F2** เปิด/ปิดหน้าต่าง, ปุ่ม `x` มุมขวาบน = `Unload()` เต็มรูปแบบ

## อัปเดตไฟล์

```bash
cd C:\decay\decayclient
git add -A
git commit -m "update: ..."
git push
```

Raw cache อยู่ไม่กี่นาที `bootstrap.lua` / `main.lua` เติม `?cb=<os.time()>` ให้เอง ถ้าดึงตรงให้เติม `?cb=1` ท้าย URL

## หมายเหตุ

- ไอคอนเป็น **Lucide** asset ID (ตรวจทุกตัวผ่าน `thumbnails.roblox.com` แล้ว state = Completed และภาพเป็นสีขาวล้วน จึงย้อมสีด้วย `ImageColor3` ได้): header, ปุ่ม minimize/expand/close, chevron ของ accordion, ปุ่ม slider, tab (Eye / Crosshair), ปุ่ม action
- Fusion 0.3 ถอด `StateObject:get()` ออกแล้ว — โค้ดอ่านค่าผ่าน `Fusion.peek`
- bundle แปลง `require(script.*)` / `require(Package.*)` เป็น `__require("Path")` ทั้งหมด จึงรันได้ใน `loadstring` ที่ `script` เป็น `nil`
- ยังไม่ได้ทดสอบใน Roblox client จริง: ที่ทดสอบคือ compile (Luau), รัน `CreateWindow`/ทุก component ด้วย mock runtime, และรัน `main.lua` ทั้งไฟล์บน mock game tree (คลิกเปิดทุก toggle → tick heartbeat 4 รอบ → `Unload`) โดยไม่มี error
- Fusion เป็น MIT license — © 2023 Elttob (<https://github.com/Elttob/Fusion>)
- RemoteSpy ไม่ได้อยู่ใน repo นี้แล้ว — แยกไปอยู่ที่ `C:\decay\remotespy\` (เครื่องมือเดี่ยว ใช้ F3 ไม่ชนกับ client)

---

## Dump feed (decayfeed v1)

The client is also the consumer of the workspace dump bus, so a dump finished by
`remotespy` or `solara-dumper` shows up here instead of going unnoticed.

| File | Role |
|---|---|
| `datafeed.lua` | the bus: publish / rescan / unseen / onChanged, plus `decayfeed/index.tsv` persistence. Exposed as `getgenv().DecayFeed`, loaded by `bootstrap.lua` before `main.lua` |
| `main.lua` | Utility tab: "Dump feed" card (newest first, `+` = unseen), a notice banner when something new arrives, "Refresh dump feed" and "Mark dump feed seen" buttons |

- also watches its own `decayfeed/index.tsv` every 5 s, so a dump made in an earlier session (or by a PC tool) is reported on the next boot
- without `writefile` the bus still runs in memory for the current session
- test: `powershell -File tests\run_feed_test.ps1` (29 checks, luau CLI, no Roblox needed)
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