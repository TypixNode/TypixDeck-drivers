# Pi5Graphics：RP1 DPI 內屏當 WDDM target（patch＋上機工具）

設計與理由：[docs/pi5_windows_v3d_dpi_target_design_2026-12.md](../../../../docs/pi5_windows_v3d_dpi_target_design_2026-12.md)。
**2026-12-01 已上機（TypixDeck CM5）：接手 DPI 成功；黑畫面根因（DWM 模糊 shader 的浮點迴圈）已修，0.1.0.1166 下 DWM 在 V3D 上合成並 flip 到 DPI。實體面板尚未目視確認。結果見 [BRINGUP_RESULTS.md](BRINGUP_RESULTS.md)。**

## 檔案

| 路徑 | 內容 |
|---|---|
| `patches/0001-…display-target.patch` | `PI5_RP1_DPI`（新檔 `display/pi5-rp1-dpi.*`）、`PI5_DISPLAY_HW` 轉送、target 2、DMM 邊界修正、`build.ps1` |
| `patches/0002-…boot-gate.patch` | `kmd/driver.cpp`：boot gate、參數、segment 放在 DPI DMA 上限內、ISR/DPC/flip publish 含 DPI |
| `patches/0003-…INF….patch` | INF `0.1.0.1161`、Parameters 預設值 |
| `patches/0004-…never-probe-HVS…` | DPI 在跑但位址對不上 POST 時直接失敗，不落到 HDMI 路徑讀 HVS |
| `patches/0005-…AUTO_REPEAT-timing-enables` | 實機修正：ARM 位元在 DMA 跑起來後會自己清掉，改用 AUTO_REPEAT＋timing enables 判斷「在跑」 |
| `patches/0006-…INF-0.1.0.1162` | 版本號 |
| `patches/0007-…one-shot…DDI-counters-handback` | DDI 計數 escape（`P5DD`）、沒 present 過就不把畫面拷回 GOP、registry one-shot（已被 0008 取代）、INF 0.1.0.1163 |
| `patches/0008-…one-shot-via-flushed-marker-file` | one-shot 改成刪除並 flush `%SystemRoot%\Pi5GpuEnableOnce.flag`、INF 0.1.0.1164（開機時仍無法生效，見結果） |
| `patches/0009-…INF-0.1.0.1165…` | 版本號（debug UMD 診斷包） |
| `patches/0011-…XAML-apps-and-Direct2D-on-V3D` | 深度模板緩衝（惰性配置、依賴深度的 draw 跳過）、BC1/2/3 與常見 UNORM 材質 CPU 轉換、更多頂點格式、失敗 shader 不重編、頂點／索引讀取一次大塊複製（D2D 約 1.7 倍）、移除 draw 中的 escape；INF 0.1.0.1175 |
| `patches/0010-…skip-untranslatable-draws-fold-float-loop-control` | shader 編譯器精確折疊浮點迴圈控制；UMD 無法轉譯的 draw 改為跳過＋計數（不再讓 runtime 移除 device）；Release 也先跑 kernel 封包驗證；跳過統計經 escape 回報 KMD；INF 0.1.0.1166 |
| `build_vm.sh` | host 上跑（環境變數 `GPU_DPI_WORK`、`BUILD_VM`）：把 `$GPU_DPI_WORK/src` 送到 Windows 建置 VM `C:\pi5win\gpudpi\<tag>`，`build.ps1 -Driver pi5-graphics`，取回 `out/<tag>`，清掉 VM 目錄 |
| `tools/*.ps1` | 裝置端：`install`、`arm`（`-NoSessionGate`）、`watchdog`（連續心跳 dead-man，不重開機）、`restore`、`heartbeat`、`capture`、`dpi_status`、`ddi_status`（含跳過的 draw 數與 shader hash）、`etw`（DXGI/DWM/D3D11/DxgKrnl ETW）、`screenshot`、`disarm`、`bootarm`／`bootwatch`（一次性開機測試） |

基準：damian5466/rpi5-windows-drivers `af8e989`（host `third_party/windows-on-arm/damian-rpi5-windows-drivers`，不在原地修改）。

## 重建
```sh
ssh <user>@<build-host>
REPO=<path-to-TypixDeck>; W=<work-dir>; rm -rf $W/src && mkdir $W/src
cd $REPO/third_party/windows-on-arm/damian-rpi5-windows-drivers && git archive HEAD | tar x -C $W/src
cd $W/src && git init -q && git add -A && git commit -qm base && git am $REPO/scripts/cm5_windows/gpu/dpi_target/patches/*.patch
GPU_DPI_WORK=$W BUILD_VM=<user>@<windows-build-vm> $REPO/scripts/cm5_windows/gpu/dpi_target/build_vm.sh release Release     # 約 30 s；VM 需要約 200 MB 暫存，完成後刪掉
```
目前上機版本 0.1.0.1175（patch 0001–0011，`<work-dir>/out/release16/`）：

| 檔案 | sha256 |
|---|---|
| `pi5-graphics/Pi5Graphics.sys` | `cec0499201c49c18ff96dce5576f5993af3f6cdfdfefd59c7cd3e7e8bab7a4f7` |
| `pi5-graphics/Pi5D3D.dll` | `773354266264906767f2a169ff4f165ed137cae267e68ecfd4d028a262f12a76` |
| `pi5-graphics/Pi5GraphicsPower.sys` | `28557395152f3dd698fa7a6ce0dfcb5b6b1ccf3916753b399a05da50634af4ea` |
| `pi5-graphics/pi5graphics.inf` | `72723299b085272286bb95e56e4f8e2e3294b44cbf4a8908d55ff055482d944a` |

（每次建置 DLL／cat 的雜湊都會變；重建後以 `build_vm.sh` 印出的為準。）

未簽章；`tools/install.ps1` 在裝置上用現有的測試憑證（`CN=CM5 Test Driver Signing`）簽 sys/dll 與新 catalog。

## 上機步驟（摘要，詳見設計文件 §4）
```powershell
# 檔案放 C:\pi5setup\gpudpi\（tools\*.ps1 直接放這層，驅動放 pkg\）
powershell -NoProfile -ExecutionPolicy Bypass -File C:\pi5setup\gpudpi\install.ps1 -Dir C:\pi5setup\gpudpi\pkg
powershell -NoProfile -ExecutionPolicy Bypass -File C:\pi5setup\gpudpi\arm.ps1 -TimeoutSec 240   # 印出 token
powershell -NoProfile -ExecutionPolicy Bypass -File C:\pi5setup\gpudpi\capture.ps1
# 要保持啟用就每隔 < TimeoutSec 送一次（dead-man switch）：
powershell -NoProfile -ExecutionPolicy Bypass -File C:\pi5setup\gpudpi\heartbeat.ps1 -Token <token>
# 結束：
powershell -NoProfile -ExecutionPolicy Bypass -File C:\pi5setup\gpudpi\disarm.ps1
```

## 診斷對照

`HKLM\HARDWARE\Pi5DisplayDiagnostics`（揮發性）：
- `Gate` = {BootGate, EnableAtBoot, Session, Open}
- `Start` stage：10 = 接手 RP1 DPI 成功；9 = DPI 接手失敗（看 Trace）；5 = 走 HDMI 路徑成功；7 = HDMI 找不到 POST
- `Trace`（{Id,Status,A,B}）：199 DPI 沒在跑或位址不是 POST（A=DPI 位址低 32、B=POST 低 32）；200 RP1 map/CHIP_ID/VOCF；201 CTRL 與 DMA 位址；202 DMA 位址 ≠ POST；203 VISIBLE/STRIDE/RGBSZ 不符；204–205 讀回的時序暫存器；206–207 PLL/CLK_DPI；208–209 配置/對映失敗；210 `DMA_READY` 不亮 → 時間制；211 FlagMode 與 PANICS；212–213 HVS L2/PV 遮罩前的值；214 segment 超出 DMA 上限；215 timer 配置失敗；216 flip 等待逾時；217 時序不可用；218 EDID 自我檢查失敗；220 接手完成（寬高、kHz）；221 交還（frames、underflows）
- `Gate` 第 5 欄 = one-shot 是否被消耗
- `HKLM\HARDWARE\Pi5RenderDiagnostics` 的 Pi5Trace 170 = gate 拒絕、171 = segment 上限改成 DPI 上限、172 = one-shot 消耗結果（A=刪除狀態、B=flush 狀態）、173 = 刪除後查詢狀態
- `ddi_status.ps1`（`P5DD` escape）：Present／SetVidPnSourceAddress／SubmitCommand／Render／CommitVidPn／CreateDevice／CreateAllocation／ControlInterrupt 呼叫次數、最後一次 source 位址、V3D job 提交／完成

`dpi_status.ps1`（`PI5_DISPLAY_STATUS` escape，DPI 時的欄位意義）：`ClockMask`=FlagMode、`Irqs`=frame 數、`Frame`=輪詢次數、`Head/Active`=DMA_ADDR_L/H、`PvControl/PvVideo/PvIntEnable/PvIntStatus`=DPI CTRL/STATUS/IRQ_EN/IRQ_FLAGS、`List[0..9]`=STRIDE, VISIBLE, SYNC, BACK, FRONT, PANICS, QOS, OMASK, underflow 次數, PollUs、`OldHead`=GOP framebuffer 低 32、`OwnHead`=2、`Reserved`=像素時鐘 Hz、`Reserved2`=RP1 CHIP_ID。

## 授權
新檔 `pi5-rp1-dpi.*` 與工具：BSD-2-Clause-Patent（與 damian 驅動一致）。`display/` 其餘檔案保留微軟 KMDOD 範例的 MS-PL 標頭。RP1 DPI 暫存器欄位參考 Linux `rp1_dpi_hw.c`（GPL，只當文件，沒有複製程式碼）。
