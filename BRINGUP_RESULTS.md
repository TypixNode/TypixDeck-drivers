# Pi5Graphics RP1 DPI target：第一次上機結果（2026-12-01）

**結論（第三輪更新）：黑畫面根因找到並修好——Windows DWM 的模糊 pixel shader 用浮點迴圈計數器，驅動的 DXBC→QPU 編譯器無法把迴圈條件折成常數 → draw 回 DXGI_DDI_ERR_UNSUPPORTED → D3D11 runtime 以「bad UMD error」移除 device → DWM 每秒約 60 次重建、從不 present。0.1.0.1166（release KMD＋release UMD）下，重啟後的 DWM 在 V3D 上合成、flip 到 RP1 DPI（Present 持續增加、0 個 draw 被跳過、DMA 內容非 0、underflow 0）。實體面板尚未目視確認。開機載入一次的方案已放棄。**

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

## 第二輪（同日）：DDI 計數、one-shot 開機測試、DWM 重啟

新增（patch 0007／0008、`tools/ddi_status.ps1`、`bootarm.ps1`、`bootwatch.ps1`）：
- `P5DD` escape：各 DDI 呼叫次數、最後一次 SetVidPnSourceAddress、V3D job 提交／完成。
- 交還修正：沒有 present 過（Presents ≤ 1）就不把 front 拷回 GOP framebuffer。
- one-shot 開機啟用：AddDevice 第一件事是消耗一次性標記（刪除＋flush＋確認消失），任一步失敗就不開 gate。
- 開機看門狗 `TypixGpuDpiBootWatch`（開機觸發、SYSTEM、跑完自刪）：gate 由 one-shot 打開就跑 300 s dead-man，否則立即還原。

| 測試 | 結果 |
|---|---|
| live arm #3（0.1.0.1163） | Present 2、SetVidPnSourceAddress 5、CommitVidPn 1；SubmitCommand≈Render 持續增加且全部完成、Fault 0；**CreateDevice 15 s 內 5376→6275（約 60/s）**、CreateAllocation 約 1300/s |
| 開機 #1（registry `EnableOnce`） | trace 172：刪除成功，但 `ZwFlushKey` = `0xC000014D`（STATUS_REGISTRY_IO_FAILED，顯示卡 AddDevice 時 hive 還不能 flush）→ 依設計**不開 gate**，Basic Display。BootWatch 在開機約 3 分鐘後才執行，還原並自刪 |
| live 測 marker 檔 one-shot（0.1.0.1164，`arm.ps1 -NoSessionGate`） | gate = {1,0,0,1,1}、標記檔已刪、stage 10：消耗邏輯本身正確 |
| 開機 #2（`%SystemRoot%\Pi5GpuEnableOnce.flag`） | 沒有 trace 172 → 開機時第一步查詢標記檔就失敗（狀態碼這版沒記）→ **不開 gate**，Basic Display。BootWatch 還原並自刪 |
| live arm #5＋強制結束 dwm.exe（winlogon 自動重啟） | 結束前：Present 0、SetVidPnSourceAddress 1（位址 0、flags 0x1）、CreateDevice 5263 遞增。新 DWM 起來 35 s 後：Present 1、SetVidPnSourceAddress 仍 1、CreateDevice 7295（仍約 60/s）。**全新的 DWM 一樣不 present** |

判讀：
- 「live 切換」不是原因：重啟後全新的 DWM 也一樣。dxgkrnl 有呼叫 SetVidPnSourceAddress（位址 0 表示還沒有 primary），V3D job 都有完成，但沒人建立 primary／present，而 D3D device 被反覆重建（載入 Pi5D3D.dll 的行程：dwm、explorer、Taskmgr、TextInputHost、ApplicationFrameHost）。最可能是 UMD／DXGI 在 DPI 拓樸（source 0→target 2、target 類型 INTERNAL、3 個 child／2 個 source）下某個查詢或建立失敗，DWM 退出 device 重試。HDMI 開機（同一份 UMD／KMD）在這台曾經正常。
- 下一步：在 arm 期間錄 ETW（DXGI、DxgKrnl、Dwm-Core、D3D10/11 provider）找 device 建立失敗的 HRESULT；在 UMD 加 CreateDevice／OpenAdapter／GetCaps 失敗計數；檢查 DXGI output 列舉（VidPN source → target 2）是否回傳錯誤。
- 開機 one-shot：顯示卡 AddDevice 時 registry 不能 flush、檔案系統（`\SystemRoot`）查詢也失敗。這個階段要做到「先持久化消耗、再啟用」，可能只能把開機啟用延到 hive 可寫之後（例如 AddDevice 先拒絕，由開機後的工作觸發重新列舉，等於 live arm）。開機 #2 後還發現 BootWatch 記錄「停用成功」，但後來裝置變回已啟用（problem 31），原因未明。
- 共重開機 2 次（使用者同意），都正常回來，每次都重新啟用 USB。

最後狀態：`ACPI\RPI1001\0` 停用（problem 22）、Basic Display OK、沒有 Typix 排程工作、沒有標記檔／Session／EnableOnce，USB／Wi‑Fi／觸控 OK。驅動套件 0.1.0.1164 留在 DriverStore（裝置停用，開機不載入）。

## 第三輪（同日）：根因與修正

| 步驟 | 證據 |
|---|---|
| ETW（DXGI、Dwm-*、Direct3D11、D3D10Level9、DxgKrnl） | 只有 dwm 在用 D3D；Direct3D11 事件 1820「Removing device due to bad UMD error」，HRESULT `0x887B0002`（DXGI_DDI_ERR_UNSUPPORTED），每次後面接整個 device 重建 |
| debug UMD 逐行程記錄 | dwm：`active shader: loop exit must be uniform and constant at token 672 opcode 3`（shader `c0a3870d`，765 words）→ `rejected draw … viewport 0,0,512,512` → `Draw failed: 887b0002`；explorer／TextInputHost／ApplicationFrameHost 沒有失敗 |
| shader 反組譯 | 兩段模糊迴圈：整數計數（每次 16 個 sample，已可折疊）＋浮點計數的收尾迴圈（`ge r3.y, r3.x, r0.z` / `breakc`，`r0.z = itof(...)`）；編譯器原本只折疊整數運算 |
| 暫時繞過（debug 旗標跳過該 draw） | device 不再重建；舊 DWM 仍不 present；重啟 DWM 後建立 primary、開始 flip（Present 43） |
| 修正（patch 0010） | 精確浮點折疊（itof／utof 含整數常數字、ftoi／ftou、add／sub／mul／比較，限兩邊都是 < 2^24 的整數值 code literal）；UMD 預設跳過無法轉譯的 draw 並計數，不再回報讓 runtime 移除 device 的錯誤 |
| 離線測試（host 上 clang 編 `native/shader.cpp`） | `c0a3870d` 在 n=0..33 都能編譯，texture lookup 數剛好 2n；n≥64 仍超過 lookup 上限（現在會被跳過而非致命） |
| live（0.1.0.1166，release＋release，接充電器） | 重啟 DWM 後 Present 182→248、SetVidPnSourceAddress 187→253、CreateDevice 穩定 18、SkippedDraws 0、job 3679/3679、Fault 0、DPI 約 58 Hz、underflow 0、DMA 在 segment 內且非 0；桌面截圖正常（DWM 合成結果，非實體面板） |

依你列的假設逐一排除：primary 建立／pin 正常（DWM 建出 1024×768 fmt 87 primary、SetDisplayMode 成功）；standard allocation 的 pitch／格式與 stride 4096 一致；輪詢 vsync 正常（ControlInterrupt 開關、通知送出、flip 有完成）。HDMI 路徑讀碼比對：vsync／flip 完成邏輯與 DPI 相同，差異只在 target id。

另：兩次斷線分析（無 bugcheck、無 dump；第二次在 GPU 未載入、USB arm 重啟 dwc2 時，未接充電）見時間軸；第一次（armed 中）無法與硬當機區分。

## 第四輪（同日）：GPU 實證與效能對比（0.1.0.1166，接充電器）

測試程式在 `bench/`：`gpubench.cpp`（D3D11 FL10_0：清 1024×768＋2000 個 64×64 貼圖四邊形、分 20 次 draw；離屏＝畫到材質、每幀等完成；上屏＝視窗 Present(1)）、`apiprobe.cpp`（API 探測＋Direct2D 測試）。都在使用者的互動 session 以無觸發排程工作執行，跑完即刪。

| 測試（各 20 秒） | V3D | CPU（WARP／Basic Display） | 倍數 |
|---|---|---|---|
| D3D11 離屏 fps（兩次） | 37.9／37.3（≈340 Mpix/s） | 18.1／18.4（≈163 Mpix/s） | ≈2.1× |
| D3D11 離屏 整機 CPU | 33–38% | 92–93% | — |
| D3D11 上屏 fps（兩次） | 20.5／25.5 | 16.4／18.7 | ≈1.3× |
| D3D11 上屏 整機 CPU | 17–24% | 87–94% | — |
| Direct2D＋DirectWrite 離屏 fps | 2.1 | 33.4 | **0.06×（V3D 慢 16 倍）** |
| Direct2D 整機 CPU | 28.7% | 58.9% | — |
| 移動視窗 20 秒：dwm CPU（兩次） | 23.8／28.5% | 35.6／36.5% | — |
| 移動視窗 20 秒：整機 CPU | 16.2／16.7% | 19.4／29.7% | — |
| WebGL Aquarium（Edge） | Edge 不肯用 V3D | 8.9 fps、CPU 100% | — |
| Microsoft Solitaire Collection | 啟動即崩潰（XAML，0xC000027B） | 正常；標題畫面 CPU 73% | — |

其他實測：
- GPU Engine 效能計數器只有 Basic Render（WARP）的 LUID，**V3D 沒有任何計數器**，所以工作管理員看不到 V3D 使用率；V3D 有在工作的證據改看驅動 job 計數（離屏測試約 200 job/s）。
- 上屏只有 20–25 fps、不到 vsync 57.7 Hz：Present 走 DWM 視窗合成（blt），還有額外成本。
- `edge://gpu`：Edge 先試 V3D，`eglCreateContext ES 3.0 failed: Requested version is not supported`（ANGLE 在 FL 10_0 只提供 ES 2.0，Chromium 需要 ES 3.0，且「ES version fallback is disabled」）→ 退回 `ANGLE_D3D11_WARP`。強開 `--enable-angle-features=allowES3OnFL100 --ignore-gpu-blocklist`：GPU 行程在 V3D 上反覆失敗（`Unable to initialize SkSurface`），被關掉全部加速。結論：要瀏覽器加速，必須真的實作 FL 10_1，不能假報。
- Solitaire：在 V3D 下兩次都在 `Windows.UI.Xaml.dll` 崩潰（WER：MoAppCrash，combase stowed E_FAIL）；disarm 後同一 App 正常。待用 debug UMD 查是哪個 D3D／D2D 呼叫失敗。
- 期間沒有 TDR、device removed、DWM 崩潰；DDI 計數 Fault 0、SkippedDraws 0。

API 支援總表見 [API_SUPPORT.md](API_SUPPORT.md)（圖表版 [api_support.html](api_support.html)）。

## 第五輪（同日）：XAML 崩潰與 Direct2D 熱點（0.1.0.1167–0.1.0.1175，接充電器）

**影響範圍（V3D armed）**：設定（全新程序）、開始功能表、Wi‑Fi 快速設定都能開，三者都載入了 Pi5D3D.dll（XAML 本身沒問題）。崩潰的是特定 App 用到的資源類型。

**根因（debug UMD 逐程序記錄；先把記錄目錄開放給 AppContainer 寫入）**，依序出現：
1. `CreateResource failed: 887b0002`：`format=45`（D24_UNORM_S8_UINT）、bind=DEPTH_STENCIL → runtime 移除 device（ETW：Direct3D11 1820「UMD reported error while device is removed」0x887A0020）→ App 崩潰。
2. 修 1 之後：`format=77`（BC3_UNORM 材質）。
3. 修 2 之後：`format=11`（R16G16B16A16_UNORM 材質）。
4. 修 3 之後：`CreateLayout failed`（頂點格式不在支援清單）。

**修正（patch 0011）**：深度模板緩衝建成惰性配置（GPU 不讀寫），DSV／清除可用；任何結果可能依賴深度或模板內容的 draw 一律跳過（不畫錯）。BC1/2/3 在上傳時由 CPU 解成 RGBA8；R16G16B16A16、R10G10B10A2、R8G8、R8、A8、B5G6R5、B5G5R5A1、B4G4R4A4 的 UNORM 取樣材質轉成每通道 8 bit（精度降低）。新增 B8G8R8A8、SNORM、16 bit 正規化與 half4 頂點格式。失敗的 shader 不再每次 draw 都重編（Solitaire 曾重編約 4400 次、9.8 秒）。

**中途事故**：0.1.0.1170 加了「draw 內經 escape 回報統計」，結果 explorer／SearchHost 在 d3d11.dll 存取違規、DWM 不斷重啟（CreateDevice 每秒 2 次）。立刻 disarm；0.1.0.1171 移除 draw 內 escape 後恢復正常。

**Direct2D 熱點（debug UMD 的 CPU 剖析，20 秒、2000 個抗鋸齒圓＋100 段文字）**：

| 版本 | fps | draw 總時間 | 頂點收集 | kernel lock | 其他 |
|---|---|---|---|---|---|
| 0.1.0.1173 | 1.80 | 17.4 s | **12.0 s**（13295 次） | 0.28 s（52885 次） | submit 1.1 s、flush 0.6 s |
| 0.1.0.1174 | 3.65 | 15.5 s | 5.2 s | 0.57 s | submit 2.0 s、flush 1.1 s、append 1.0 s、order 0.9 s |

最大瓶頸是頂點收集逐元素讀寫合併（write-combined、不快取）的頂點緩衝；改成每個 draw 每個緩衝一次大塊複製到快取記憶體，並共用 kernel lock。剩下的時間分散在批次組裝與 CPU 端頂點處理（這個驅動的頂點抓取在 CPU 上做，是架構限制）。

**release 0.1.0.1175 實測**：

| 項目 | 結果 |
|---|---|
| Direct2D（V3D／WARP） | 3.59 fps／33.9 fps（之前 2.1／33.4）；仍慢約 9 倍 |
| D3D11 離屏（V3D／WARP） | 41.3／19.5 fps（之前 37.6／18.2） |
| D3D11 上屏（V3D／WARP） | 26.4／18.3 fps |
| Microsoft Solitaire Collection | 在 V3D 上執行、0 崩潰；程序 CPU 47.7%／單核（Basic Display 時 275%）；有 2 個 shader 因頂點 varying 數超過編譯器上限被跳過（登入／載入對話框的文字等少數內容不顯示） |
| 小算盤、記事本（WinUI） | 在 V3D 上執行、0 崩潰 |
| DWM | 單一程序、CreateDevice 穩定、Fault 0 |

**FL 10_1 評估（未實作）**：需要 D3D10.1 DDI 介面（UMD 新入口與結構）、MSAA 4×（目前完全不支援多重取樣）、cube map 陣列、每個 render target 獨立混合、Gather4 等。V3D 7.1 硬體有 MSAA 4× 與 cube map；主要工作在 UMD／shader 編譯器（目前只支援單一 2D 材質格式家族、無深度測試、頂點抓取在 CPU）。實作 FL 10_1 才能讓 Edge／Chrome 用 GPU（ANGLE 需要它才給 OpenGL ES 3.0）。估計數週到數月。
