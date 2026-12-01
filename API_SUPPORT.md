# Pi 5 V3D Windows 驅動：繪圖 API 支援表（TypixDeck 內建 DPI 屏）

> 2026-12-01，驅動版本 0.1.0.1166（KMD＋UMD 皆 release）。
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
| Direct3D 11（功能層級 10_0） | ✅ 可用 | 實測 | D3D11 runtime 以 down-level 方式走 D3D10 DDI。桌面合成器（DWM）就是用它，已確認畫面由 V3D 合成並送到 DPI 屏。 |
| Direct3D 11（功能層級 10_1、11_0 以上） | ❌ 不支援 | 原始碼 | 驅動只回報 10_0。多數新遊戲要求 11_0，無法執行。 |
| Direct3D 10.0 | ✅ 可用 | 原始碼 | UMD 直接實作的介面。 |
| Direct3D 10.1 | ❓ 待測 | 原始碼 | 沒有 10.1 介面，預期建立 device 失敗或降到 10.0。 |
| Direct2D | 🟡 應可用、走 GPU | 推論 | 建在 D3D11 之上，FL 10_0 足夠。待實測 fps 與 GPU 使用率。 |
| DirectWrite（文字） | 🟡 應可用、走 GPU | 推論 | 經 Direct2D 繪製。 |
| WebGL 1（Edge） | ❓ 待測 | — | Edge 經 ANGLE 用 D3D11；是否開啟看 `edge://gpu`。 |
| WebGL 2（Edge） | ❓ 待測 | 推論 | ANGLE 對 WebGL 2 的 D3D11 要求可能高於 FL 10_0，可能被關閉。 |
| Compute shader（CS 4.0） | ❓ 待測 | — | FL 10_0 的計算著色器是選用能力。 |
| Direct3D 9 | ❌ 不支援 | 原始碼 | UMD 沒有 D3D9 入口。D3D9 程式（很多 2000 年代遊戲、部分舊工具）無法建立硬體 device。 |
| Direct3D 12 | ❌ 不支援 | 架構 | 需要 WDDM 2.0 以上的驅動模型。 |
| OpenGL | ❌ 沒有硬體驅動 | 架構 | 沒有 OpenGL ICD；微軟的 OpenGL 相容套件建在 D3D12 上，也用不了。 |
| Vulkan | ❌ 不支援 | 架構 | 沒有 Vulkan 驅動。 |
| GDI（一般視窗介面） | CPU 繪製、GPU 合成 | 架構 | WDDM 下 GDI 本來就由 CPU 畫，再由 DWM 用 GPU 合成；各家顯示卡相同。 |
| 硬體影片解碼（DXVA） | ❌ 不支援 | 原始碼 | 驅動未實作影片 DDI，影片由 CPU 解碼。 |

## 已知限制

- 開機時無法自動載入：顯示驅動載入時登錄與檔案系統還不能寫入，安全的「只啟用一次」機制做不到；目前靠開機後手動啟用並重啟 DWM。
- 垂直同步用輪詢，不是硬體中斷。
- 背光開關與亮度調整未做。
- 內建屏與 HDMI 不能同時輸出。
- 著色器編譯器：迴圈次數 ≥64 的模糊效果仍超出材質讀取上限，該次繪圖會被跳過（不再讓 device 被移除）。

## 想要更廣的支援要做什麼

| 目標 | 需要的工作 |
|---|---|
| 功能層級 10_1／11_0 | 補 D3D10.1／D3D11 DDI、補著色器編譯器與材質格式支援；V3D 硬體能力需逐項核對 |
| D3D9 遊戲 | 實作 D3D9 UMD 介面 |
| D3D12 | 改為 WDDM 2.x 驅動模型，工作量最大 |
| OpenGL | 需要 D3D12 後才能用微軟的 GLOn12，或自寫 ICD |
