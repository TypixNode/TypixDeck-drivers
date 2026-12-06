# Pi 5 V3D Windows 驅動：繪圖 API 支援表（TypixDeck 內建 DPI 屏）

> 2026-12-01，驅動版本 0.1.0.1175（KMD＋UMD 皆 release）。
> 「實測」＝在 TypixDeck（CM5、Windows 11 Pro 25H2 ARM64）上量到；「原始碼」＝讀驅動原始碼得出；「推論」＝依 Windows 架構推得，尚未實測。
> 實測數字（fps、CPU、GPU 使用率）由 bring-up 測試補進 [BRINGUP_RESULTS.md](BRINGUP_RESULTS.md)，本表跟著更新。
> 圖表版：[api_support.html](api_support.html)

## 驅動架構

- 核心模式驅動（KMD）：WDDM 1.2，顯示輸出接內建 RP1 DPI 屏（1024×768、約 58 Hz）。
- 使用者模式驅動（UMD，`Pi5D3D.dll`）：只匯出 `OpenAdapter10`／`OpenAdapter10_2`，`CreateDevice` 只接受 `D3D10_0` 與 `D3D10_0_7` 介面（`native/umd.cpp`）。沒有 D3D10.1、D3D11 專用 DDI，也沒有 D3D9 入口。
- 對外回報功能層級：**10_0**（dxdiag 實測）。

## 支援表

| API | 狀態 | 依據 | 說明 |
|---|---|---|---|
| Direct3D 11（功能層級 10_0） | ✅ 可用 | 實測 | D3D11 runtime 以 down-level 走 D3D10 DDI；建 device 回報 `Pi 5 V3D (TypixDeck RP1 DPI)`、FL 0xa000。DWM 用它合成。測試場景（2000 個貼圖四邊形，離屏）**41.3 fps vs WARP 19.5 fps（約 2.1 倍）**，整機 CPU 30% vs 91%（0.1.0.1175）。 |
| 深度／模板測試 | 🟡 只有緩衝、沒有測試 | 實測 | 可建立 D24S8／D32／D16 深度模板緩衝與檢視（App 不再崩潰），但硬體深度測試未實作；結果會依賴深度或模板內容的 draw 會被跳過（不會畫錯）。 |
| 壓縮材質 BC1／BC2／BC3 | ✅ 可用（CPU 解壓） | 實測 | 上傳時由 CPU 解成 RGBA8；記憶體用量是原本的 4–8 倍。 |
| Direct3D 11（功能層級 10_1、11_0 以上） | ❌ 不支援 | 實測 | 只要求 FL 11_0 建 device：`0x887A0004`（DXGI_ERROR_UNSUPPORTED）。多數新遊戲要求 11_0，無法執行。 |
| Direct3D 10.0（含 D3D10.1 API 以 FL 10_0 建立） | ✅ 可用 | 實測 | `D3D10CreateDevice1(…, FL10_0)` 成功，adapter＝V3D。 |
| Direct3D 10.1（FL 10_1） | ❌ 不支援 | 實測 | `D3D10CreateDevice1(…, FL10_1)`：`0x80004002`（E_NOINTERFACE）。 |
| Direct2D | 🟡 可用但比 CPU 慢 | 實測 | 2000 個抗鋸齒圓＋100 段文字（離屏）：V3D **3.6 fps**（0.1.0.1166 是 2.1），WARP（CPU）**33.9 fps**，仍慢約 9 倍。剖析：時間花在 CPU 端頂點收集與批次組裝（這個驅動的頂點抓取在 CPU 上做）；已把讀寫合併記憶體逐元素讀取改成整段複製。 |
| DirectWrite（文字） | 🟡 可用但比 CPU 慢 | 實測 | 上面 Direct2D 測試的文字就是 DirectWrite，經 V3D 繪製成功，速度同上。 |
| WebGL 1／2（Edge） | ❌ 不走 GPU（改用 CPU） | 實測 | `edge://gpu`：Edge 試 V3D 時 `eglCreateContext ES 3.0 failed … Requested version is not supported`，因為 ANGLE 在 FL 10_0 只給 OpenGL ES 2.0，而 Chromium 要求 ES 3.0。於是退回 WARP（`ANGLE_D3D11_WARP`、SwANGLE），WebGL、合成、Canvas 全是「Software only」。WebGL Aquarium（預設魚數）**8.9 fps、整機 CPU 100%**。加 `--ignore-gpu-blocklist --enable-angle-features=allowES3OnFL100` 強開：GPU 行程在 V3D 上反覆崩潰，所有加速被關閉。要讓它開，必須真的做到 FL 10_1（不准假報）。 |
| Compute shader（CS 4.x） | ❌ 不支援 | 實測 | `D3D11_FEATURE_D3D10_X_HARDWARE_OPTIONS` 回報 0。 |
| Direct3D 9 | ❌ 不支援 | 實測 | `Direct3DCreate9Ex` 成功、adapter 名稱是 V3D，但 `CreateDeviceEx(HAL)` 不論硬體或軟體頂點處理都回 `0x8876086A`（D3DERR_NOTAVAILABLE）。D3D9 程式會報「無法初始化 Direct3D」之類錯誤。 |
| Direct3D 12 | ❌ 不支援 | 實測 | `D3D12CreateDevice`：`0x887A0004`。Edge 的 Dawn 資訊也只看到 WARP 的 D3D12。 |
| OpenGL | ❌ 沒有硬體驅動 | 實測 | WGL 拿到的是 `GDI Generic`、OpenGL 1.1（微軟軟體實作）。 |
| Vulkan | ❌ 不支援 | 實測 | `vkCreateInstance` 回 -9（VK_ERROR_INCOMPATIBLE_DRIVER，沒有 ICD）。 |
| GDI（一般視窗介面） | CPU 繪製、GPU 合成 | 實測＋架構 | 視窗內容由 CPU 畫，DWM 用 V3D 合成。移動視窗 20 秒：dwm CPU **24–29%（V3D）vs 36–37%（Basic Display）**。 |
| 硬體影片解碼（DXVA） | ❌ 不支援 | 原始碼／實測 | 驅動未實作影片 DDI；`edge://gpu` 顯示影片解碼與編碼都是 Software only。 |
| UWP／XAML、WinUI 應用 | ✅ 可用（少數效果缺） | 實測 | 設定、開始功能表、快速設定、小算盤、記事本、Microsoft Solitaire Collection 都在 V3D 上執行、0 崩潰。接龍原本崩潰的原因依序是：深度模板緩衝（D24S8）、BC3 壓縮材質、R16G16B16A16 材質、頂點格式不支援 → 0.1.0.1175 已補。接龍程序 CPU 47.7%／單核（Basic Display 時 275%）。仍有 2 個 shader 因頂點 varying 數超過編譯器上限被跳過（少數對話框文字不顯示）。 |

### 怎麼判斷是 GPU 在畫（給使用者）

- 設定 → 系統 → 顯示器 → 進階顯示：顯示卡寫「Pi 5 V3D (TypixDeck RP1 DPI)」（Basic Display 時是「Microsoft Basic Display Driver」）。
- 裝置管理員 → 顯示卡：同上的名稱、沒有驚嘆號。
- `dxdiag` → 顯示：卡名 Pi 5 V3D、驅動模型 WDDM 1.2、功能層級 10_0。
- 注意：工作管理員的 GPU 使用率圖**看不到 V3D**（驅動沒有提供 GPU Engine 計數器，只看得到 Microsoft Basic Render Driver），所以那裡顯示 0% 不代表沒在用 GPU；遠端用驅動的 job 計數（`ddi_status.ps1` 的 JobsSubmitted）確認有在跑。

## 已知限制

- 開機時無法自動載入：顯示驅動載入時登錄與檔案系統還不能寫入，安全的「只啟用一次」機制做不到；目前靠開機後手動啟用並重啟 DWM。
- 垂直同步用輪詢，不是硬體中斷。
- 背光開關與亮度調整未做。
- 內建屏與 HDMI 不能同時輸出。
- 著色器編譯器：迴圈次數 ≥64 的模糊效果仍超出材質讀取上限，該次繪圖會被跳過（不再讓 device 被移除）。
- Direct2D／DirectWrite 在 V3D 上比 CPU 慢約 9 倍（CPU 端頂點處理）。
- 深度／模板測試未實作；依賴它的 draw 被跳過。部分 16 bit 材質降為 8 bit。
- 頂點 varying 數超過編譯器上限的 shader 會被跳過。
- 工作管理員看不到 V3D 的 GPU 使用率（沒有 GPU Engine 計數器）。

## 想要更廣的支援要做什麼

| 目標 | 需要的工作 |
|---|---|
| 功能層級 10_1／11_0 | 補 D3D10.1 DDI、MSAA 4×、cube map 陣列、每個 render target 獨立混合、Gather4，以及硬體深度測試、GPU 端頂點抓取；V3D 7.1 硬體有 MSAA 4× 與 cube map，工作主要在 UMD／shader 編譯器。估計數週到數月（評估，未開始） |
| D3D9 遊戲 | 實作 D3D9 UMD 介面 |
| D3D12 | 改為 WDDM 2.x 驅動模型，工作量最大 |
| OpenGL | 需要 D3D12 後才能用微軟的 GLOn12，或自寫 ICD |
| Edge／Chrome 的 WebGL 與 GPU 加速 | 真正支援 FL 10_1（ANGLE 才會給 OpenGL ES 3.0） |
