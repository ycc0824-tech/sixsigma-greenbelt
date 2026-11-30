# 六標準差綠帶互動題庫

GitHub Pages 前端 + 共用 Supabase 專案中的獨立資料 Schema。

## 專案位置
- GitHub：`ycc0824-tech/sixsigma-greenbelt`
- GitHub Pages 網站根目錄：`/`
- Supabase 專案：`industrial-engineering-study`
- Supabase Project URL：`https://gecedimfccieagrhsbds.supabase.co`
- 專用資料 Schema：`sixsigma`

## 架構與資料隔離
- GitHub Pages：提供 300 題六標準差綠帶互動題庫。
- Supabase Auth：共用 `industrial-engineering-study` 專案的帳號驗證服務；同一 Supabase 專案帳號可直接登入。
- PostgreSQL：六標準差學習資料只寫入 `sixsigma` Schema，不使用工業工程管理題庫的 `public` 資料表。
- API：前端只呼叫 `public.ssgb_cloud_*` RPC；資料表本體位於獨立 `sixsigma` Schema。
- RLS：會員僅能讀寫自己的學習資料；管理者僅能讀取全體六標準差資料，無修改或刪除他人資料的政策。
- 管理者角色使用 `app_metadata.ssgb_role=admin`，不使用可由使用者自行修改的 `user_metadata`。
- 本機快取依登入帳號分開，避免共用裝置上不同會員的作答資料互相混入。

## 檔案
- `index.html`：題庫、帳號登入、跨裝置同步、管理者唯讀後台。
- `config.js`：Supabase 專案網址及 Publishable Key（前端公開金鑰）。
- `supabase-schema.sql`：獨立資料 Schema、資料表、RLS 與安全 RPC 函式。

## 資料庫初始化
本次已將 `sixsigma` Schema、資料表、RLS 與 RPC 函式套用至 Supabase 專案。`supabase-schema.sql` 保留作為部署備份與版本管理用途。

## 管理者授權
管理者帳號尚待指定。確認本人要使用的 Supabase Auth 電子郵件後，才會授予該帳號六標準差管理者權限。授權使用 `auth.users.raw_app_meta_data` 的 `ssgb_role=admin`，完成後須登出再登入以更新 JWT。

## GitHub Pages
在 GitHub 儲存庫 Settings → Pages，將 Source 設為 Deploy from a branch、Branch 設為 `main`、資料夾設為 `/ (root)`。網站網址：

`https://ycc0824-tech.github.io/sixsigma-greenbelt/`

## 安全原則
- 前端只使用 Publishable Key；此金鑰設計上可公開。
- 不得將 `service_role`、Secret Key、資料庫密碼或個人存取權杖放入前端、GitHub 或 `config.js`。
- 管理者權限只存在於 Supabase `app_metadata`，並由資料庫 RLS 與 RPC 再次驗證。
- 本後台為唯讀查詢，不提供會員資料編輯或刪除功能。