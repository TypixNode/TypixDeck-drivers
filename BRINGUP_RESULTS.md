# Pi5Graphics RP1 DPI target：第一次上機結果（2026-12-01）

**結論：驅動能接手 RP1 DPI（StartDevice stage 10、裝置 OK、1024×768@57、WDDM 1.2／FL 10_0），但實體面板全黑（使用者在現場目視確認），所以還沒成功。已 disarm 回 Basic Display。**

## 上機前修正（相對 2026-12-01 編譯版）
| patch／檔案 | 內容 |
|---|---|
| `patches/0004-…never-probe-HVS…` | DPI 在跑但位址對不上 POST 時直接失敗（stage 9），不再落到 HDMI `FindPostPort` 去讀 HVS |
| `patches/0005-…AUTO_REPEAT-timing-enables` | 實機 DPI `CONTROL=0x007E6E02`：**ARM 位元在 DMA 跑起來後被硬體清掉**。原本要求 ARM\|AUTO_REPEAT 讓 Probe 永遠失敗；改成 AUTO_REPEAT＋6 個 timing enable |
| `patches/0006-…INF-0.1.0.1162` | 版本號往上加，讓同機重裝能取代舊套件 |
| `tools/watchdog.ps1` | 改成連續心跳的 dead-man switch（每次 heartbeat 都要在 TimeoutSec 內），回滾時也關 gate、刪工作；**不再強制重開機** |
| `tools/arm.ps1` | 排程工作允許電池供電啟動／不因電池停止、無執行時限；watchdog 沒跑起來就不啟用 adapter；版本檢查接受 0.1.0.116x |
| `tools/disarm.ps1` | 先刪 token 讓 watchdog 自行結束，再停用＋刪工作 |
| `tools/dpi_status.ps1` | session 0（SSH）沒有 GDI 顯示名稱，改用 `D3DKMTEnumAdapters2` 找 adapter；函式 `H` 與內建別名 `h`（Get-History）衝突，改名 `Hx` |

## 上機紀錄
| 次 | 版本 | 結果 |
|---|---|---|
| 安裝（gate 關） | 0.1.0.1161 | RPI1001 維持 problem 22、BootGate=1、Basic Display 正常 |
| arm #1 | 0.1.0.1161 | Probe 失敗（trace 199，DPI 位址讀到 0 因為 ARM 檢查）→ 落到 FindPostPort（115）→ Code 10。**DPI 開機時讀 HVS 沒有當機**。沒送心跳，watchdog 在 240 s 自動停用、關 gate、刪工作（回滾路徑實測可用） |
| arm #2 | 0.1.0.1162 | 見下 |

arm #2 證據（遠端）：
- `Pi5DisplayDiagnostics`：Gate {1,0,1,1}；Start stage 10；trace 220 = 1024×768、53000 kHz（PLL_VIDEO／CLK_DPI 解出來的值，和設計一致）；211 FlagMode=1（`DMA_READY` 會亮，輪詢 vblank 可用）；212/213 HVS L2 mask＝0、PV IRQ＝0（讀寫 HVS 沒事）。
- `dpi_status`（escape）：Owned 1、約 59 frame/s、Underflows 0、PANICS 0、CONTROL 不變、Stride 4096、DMA 位址＝WDDM segment 裡的 primary（< 3 GB）、**Presents 1、取樣的 4 個像素全是 0**。
- `Win32_VideoController`：Pi 5 V3D (TypixDeck RP1 DPI)、OK、1024×768、57 Hz；dxdiag：WDDM 1.2、DDI 11.1、FL 10_0/9_x、共用 256 MB。
- 遠端桌面截圖整張黑；DWM 行程沒有重啟（PID 從開機起不變）。
- **實體面板：全黑（使用者現場確認；面板、背光、MUX 正常，可切到 ESP32 儀表板）。**
- disarm：trace 221 交還成功（latch 確認、underflow 0），回到 Basic Display，gate 關、無殘留排程工作；USB（DWC2）、Wi‑Fi、觸控正常。

## 判讀
- DPI 掃描本身是活的（frame 計數、無 underflow、時序／PLL／CONTROL 沒被改），位址也在已證實可達的 3 GB 以下。黑畫面的直接原因是 **DMA 指向的 primary 內容全是 0、只有 1 次 present**：DWM 從沒把桌面畫進這個 primary（截圖也是黑的，與實體面板一致）。
- 所以問題在 WDDM／DWM 那側（live 接手後 DWM 沒有在新 adapter 上重建或沒有 present），不是 RP1 DPI 位址／格式。下一步要查：dxgkrnl 是否送了 SetVidPnSourceAddress 以外的 present、DWM 事件、render diagnostics 的 V3D job 數、`Present` DDI 呼叫次數；HDMI 路徑（同一份 kmd）在 HDMI 開機時是好的。
- 交還時 `Stop()` 會把目前 front（這次是全黑）拷回 GOP framebuffer；若 Basic Display 沒重畫，面板可能維持黑畫面直到有東西重繪。應改成「沒有真的 present 過就不拷貝」。

## 需要人在現場才能驗的
- 實體面板內容（每次 arm／disarm 後）。
- disarm 後面板是否回到 Windows 桌面（本次 disarm 後尚未確認）。
