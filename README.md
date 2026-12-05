# decay-loadstring-client

Roblox `loadstring` scripts for the decayclient UI, served straight from GitHub Raw.

- owner: **Yangkai1545**
- repo: **decay-loadstring-client**
- branch: **main**
- repo must be **public** for `raw.githubusercontent.com` to be readable without a token

## ไฟล์ในโปรเจกต์

| ไฟล์ | สถานะ | หน้าที่ |
|---|---|---|
| `fusion-0.3-bundle.lua` | มีแล้ว | Fusion **0.3** (`v0.3-beta`, commit `77e6035`) bundle เป็นไฟล์เดียว คืนค่าเป็นตาราง `Fusion` |
| `bootstrap.lua` | มีแล้ว | entry point สำหรับ `loadstring` — ดึง Fusion bundle แล้วโหลด `ui_lib.lua` / `main.lua` ให้อัตโนมัติถ้ามีไฟล์ |
| `ui_lib.lua` | ยังไม่มี | UI module (Phase 3 ของ `ruleprompt.md`) |
| `main.lua` | ยังไม่มี | client script (Phase 3 ของ `ruleprompt.md`) |

## URL ที่ใช้ได้ทันที

```
https://raw.githubusercontent.com/Yangkai1545/decay-loadstring-client/main/bootstrap.lua
https://raw.githubusercontent.com/Yangkai1545/decay-loadstring-client/main/fusion-0.3-bundle.lua
https://raw.githubusercontent.com/Yangkai1545/decay-loadstring-client/main/ui_lib.lua
https://raw.githubusercontent.com/Yangkai1545/decay-loadstring-client/main/main.lua
```

## วิธีใช้ใน executor

ทางที่แนะนำ (โหลดทุกอย่างผ่าน bootstrap):

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Yangkai1545/decay-loadstring-client/main/bootstrap.lua"))()
```

หรือเอา Fusion ตรง ๆ ไปใส่ `CONFIG.FUSION_URL` ของ `ui_lib.lua`:

```lua
local Fusion = loadstring(game:HttpGet("https://raw.githubusercontent.com/Yangkai1545/decay-loadstring-client/main/fusion-0.3-bundle.lua"))()
print(Fusion.version.major, Fusion.version.minor) -- 0 3
```

`bootstrap.lua` เซ็ต `getgenv().Fusion` และ `getgenv().DecayClientBase` ให้ด้วย และคืนค่าเป็นตาราง `{ Fusion, UI, base, version }`

## อัปเดตไฟล์

```bash
cd C:\decay\decayclient
git add -A
git commit -m "update: ..."
git push
```

Raw cache อยู่ไม่กี่นาที `bootstrap.lua` เติม `?cb=<os.time()>` ให้เอง (`CONFIG.NO_CACHE`) ถ้าดึงตรงด้วยตัวเองให้เติม `?cb=1` ท้าย URL

## หมายเหตุ

- bundle แปลง `require(script.*)` / `require(Package.*)` ทั้งหมดเป็น `__require("Path")` แล้ว จึงรันได้ใน `loadstring` ที่ `script` เป็น `nil`
- ไม่มี `require` ค้างในไฟล์, module graph ไม่มี cycle, 67 modules
- ถ้าเปลี่ยนชื่อบัญชี/repo ให้แก้ `CONFIG.BASE_URL` ใน `bootstrap.lua` หรือตั้ง `getgenv().DECAYCLIENT_BASE` ก่อนรัน
- Fusion เป็น MIT license — © 2023 Elttob (<https://github.com/Elttob/Fusion>)
