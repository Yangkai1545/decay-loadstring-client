# decayclient

Roblox `loadstring` scripts for the decayclient UI, served straight from GitHub Raw.

- owner: **Yangkai1545**
- repo: **decayclient** (public)
- branch: **main**

## ไฟล์ในโปรเจกต์

| ไฟล์ | สถานะ | หน้าที่ |
|---|---|---|
| `fusion-0.3-bundle.lua` | มีแล้ว | Fusion **0.3** (`v0.3-beta`, commit `77e6035`) bundle เป็นไฟล์เดียว คืนค่าเป็นตาราง `Fusion` |
| `bootstrap.lua` | มีแล้ว | entry point สำหรับ `loadstring` — ดึง Fusion bundle แล้วโหลด `ui_lib.lua` / `main.lua` ให้อัตโนมัติถ้ามีไฟล์ |
| `ui_lib.lua` | ยังไม่มี | UI module (Phase 3 ของ `ruleprompt.md`) |
| `main.lua` | ยังไม่มี | client script (Phase 3 ของ `ruleprompt.md`) |

## 1. สร้าง repo บน GitHub (ทำครั้งเดียว)

ผ่านเว็บ: <https://github.com/new> → Repository name = `decayclient` → **Public** → Create repository (ไม่ต้องติ๊ก README)

หรือใช้ `gh` CLI (ถ้าติดตั้งและล็อกอินแล้ว):

```bash
gh repo create Yangkai1545/decayclient --public --source=. --remote=origin --push
```

## 2. commit แล้ว push

repo นี้ `git init` (branch `main`) + `git add` ไฟล์ทั้งหมดไว้แล้ว เหลือคำสั่งนี้:

```bash
cd C:\decay\decayclient
git config user.name  "Yangkai1545"
git config user.email "yangkai1545@gmail.com"
git commit -m "decayclient: Fusion 0.3 bundle + loadstring bootstrap"
git remote add origin https://github.com/Yangkai1545/decayclient.git
git push -u origin main
```

## 3. ถ้าใช้บัญชีหรือชื่อ repo อื่น

แก้ที่:

- `bootstrap.lua` → `CONFIG.BASE_URL`
- `README.md` (เอกสารนี้) → ทุก URL

หรือไม่แก้ไฟล์เลย แล้วตั้งก่อนรัน:

```lua
getgenv().DECAYCLIENT_BASE = "https://raw.githubusercontent.com/<USER>/<REPO>/main/"
```

## 4. URL หลัง push

```
https://raw.githubusercontent.com/Yangkai1545/decayclient/main/bootstrap.lua
https://raw.githubusercontent.com/Yangkai1545/decayclient/main/fusion-0.3-bundle.lua
https://raw.githubusercontent.com/Yangkai1545/decayclient/main/ui_lib.lua
https://raw.githubusercontent.com/Yangkai1545/decayclient/main/main.lua
```

## 5. วิธีใช้ใน executor

ทางที่แนะนำ (โหลดทุกอย่างผ่าน bootstrap):

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Yangkai1545/decayclient/main/bootstrap.lua"))()
```

หรือเอา Fusion ตรง ๆ ไปใส่ `CONFIG.FUSION_URL` ของ `ui_lib.lua`:

```lua
local Fusion = loadstring(game:HttpGet("https://raw.githubusercontent.com/Yangkai1545/decayclient/main/fusion-0.3-bundle.lua"))()
print(Fusion.version.major, Fusion.version.minor) -- 0 3
```

## 6. อัปเดตไฟล์แล้ว executor ยังได้ของเก่า?

GitHub Raw cache ไว้ไม่กี่นาที `bootstrap.lua` เติม query `?cb=<os.time()>` ให้แล้ว (`CONFIG.NO_CACHE`) ถ้าดึงตรงด้วยตัวเองให้เติม `?cb=1` ท้าย URL

## 7. หมายเหตุ

- bundle นี้แปลง `require(script.*)` / `require(Package.*)` ทั้งหมดเป็น `__require("Path")` แล้ว จึงรันได้ใน `loadstring` ที่ `script` เป็น `nil`
- ไม่มี `require` ค้างในไฟล์, module graph ไม่มี cycle, 67 modules
- Fusion เป็น MIT license — © 2023 Elttob (<https://github.com/Elttob/Fusion>)
