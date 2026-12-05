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
| `remotespy.lua` | **RemoteSpy** ไฟล์เดียวจบ (ไม่พึ่ง Fusion/HTTP): OUT/IN log, dedupe, block, replay, copy, filter, Remotes tab — ออกแบบให้รันบน Solara |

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

ไม่รวม movement (speed/jump/fly) ตามที่ตกลง — เลี่ยง anti-cheat
ทุกอย่างเป็น client-side ไม่มีการยิง remote ของเกม

## URL ที่ใช้ได้ทันที

```
https://raw.githubusercontent.com/Yangkai1545/decay-loadstring-client/main/bootstrap.lua
https://raw.githubusercontent.com/Yangkai1545/decay-loadstring-client/main/ui_lib.lua
https://raw.githubusercontent.com/Yangkai1545/decay-loadstring-client/main/main.lua
https://raw.githubusercontent.com/Yangkai1545/decay-loadstring-client/main/fusion-0.3-bundle.lua
https://raw.githubusercontent.com/Yangkai1545/decay-loadstring-client/main/remotespy.lua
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

## RemoteSpy (ไฟล์เดียว)

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Yangkai1545/decay-loadstring-client/main/remotespy.lua"))()
```

หรือ copy ทั้งไฟล์ `remotespy.lua` ไป paste ใน Solara แล้วรัน — ไม่ต้องโหลดอะไรเพิ่ม

- **OUT** (client → server): hook `__namecall` จับ `FireServer` / `InvokeServer` ของ `RemoteEvent`, `RemoteFunction`, `UnreliableRemoteEvent` พร้อม argument
- **IN** (server → client): wrap `RemoteEvent.OnClientEvent` ตอนเกมอ่าน signal และ wrap `RemoteFunction.OnClientInvoke` ตอนเกมเซ็ต (รวมของที่เซ็ตไว้ก่อนสคริปต์รัน ผ่านการสแกน)
- แต่ละแถว: **Replay** (ยิงซ้ำ, OUT), **Block** (ตัด call ตาม remote+method), **Copy**
- ทูลบาร์: filter, IN/OUT on-off, Copy All, Clear; แท็บ **Remotes** สแกน remote ทั้งเกม (RE/RF/URE) + copy path
- Dedupe: call เดิมภายใน 0.12s ยุบเป็นตัวนับ `×N`
- **F2** โชว์/ซ่อน, ลาก header เพื่อย้าย, ปุ่ม `–` ย่อ, `x` = `Unload()` (คืน metatable เดิมทั้งหมด)
- Re-run = `Unload()` ตัวเก่าก่อนอัตโนมัติ (เก็บใน `getgenv().DecayRemoteSpy`)

ข้อจำกัดบน Solara: ไม่มี `hookfunction` / `getconnections` / `getgc` จึงย้อนไป hook connection ที่เกมต่อไว้ **ก่อน** สคริปต์รันไม่ได้ — OUT ครบเสมอ, IN เฉพาะ connection ที่เกิดหลังโหลด (ข้อความนี้แสดงใน footer ด้วย)

## อัปเดตไฟล์

```bash
cd C:\decay\decayclient
git add -A
git commit -m "update: ..."
git push
```

Raw cache อยู่ไม่กี่นาที `bootstrap.lua` / `main.lua` เติม `?cb=<os.time()>` ให้เอง ถ้าดึงตรงให้เติม `?cb=1` ท้าย URL

## หมายเหตุ

- Fusion 0.3 ถอด `StateObject:get()` ออกแล้ว — โค้ดอ่านค่าผ่าน `Fusion.peek`
- bundle แปลง `require(script.*)` / `require(Package.*)` เป็น `__require("Path")` ทั้งหมด จึงรันได้ใน `loadstring` ที่ `script` เป็น `nil`
- ยังไม่ได้ทดสอบใน Roblox client จริง: ที่ทดสอบคือ compile (Luau) + รัน `CreateWindow`/ทุก component ด้วย mock runtime ใน lune
- `remotespy.lua`: ทดสอบแบบเดียวกัน (mock runtime ใน lune ยิง `__namecall` / `OnClientEvent` จริง) ผ่านทุกเคส OUT, IN, dedupe, block ทั้งสองทาง, filter, caller-skip, unload — ยังไม่ได้รันใน Solara จริง
- Fusion เป็น MIT license — © 2023 Elttob (<https://github.com/Elttob/Fusion>)
