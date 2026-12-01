# Pi5Graphics：RP1 DPI 內屏當 WDDM target（patch＋上機工具）

設計與理由：[docs/pi5_windows_v3d_dpi_target_design_2026-12.md](../../../../docs/pi5_windows_v3d_dpi_target_design_2026-12.md)。
**2026-12-01 只編譯通過，沒有上過機。**

## 檔案

| 路徑 | 內容 |
|---|---|
| `patches/0001-…display-target.patch` | `PI5_RP1_DPI`（新檔 `display/pi5-rp1-dpi.*`）、`PI5_DISPLAY_HW` 轉送、target 2、DMM 邊界修正、`build.ps1` |
| `patches/0002-…boot-gate.patch` | `kmd/driver.cpp`：boot gate、參數、segment 放在 DPI DMA 上限內、ISR/DPC/flip publish 含 DPI |
| `patches/0003-…INF….patch` | INF `0.1.0.1161`、Parameters 預設值 |
| `build_vm.sh` | host 上跑：把 `~/pi5win_work/gpu_dpi/src` 送到 Windows 建置 VM `C:\pi5win\gpudpi\<tag>`，`build.ps1 -Driver pi5-graphics`，取回 `out/<tag>`，清掉 VM 目錄 |
| `tools/*.ps1` | 裝置端：`install`、`arm`、`watchdog`、`restore`、`heartbeat`、`capture`、`dpi_status`、`screenshot`、`disarm` |

基準：damian5466/rpi5-windows-drivers `af8e989`（host `third_party/windows-on-arm/damian-rpi5-windows-drivers`，不在原地修改）。

## 重建
```sh
ssh <user>@<build-host>
W=~/pi5win_work/gpu_dpi; rm -rf $W/src && mkdir $W/src
cd ~/github/eggfly/TypixDeck/third_party/windows-on-arm/damian-rpi5-windows-drivers && git archive HEAD | tar x -C $W/src
cd $W/src && git init -q && git add -A && git commit -qm base && git am ~/github/eggfly/TypixDeck/scripts/cm5_windows/gpu/dpi_target/patches/*.patch
$W/build_vm.sh release Release     # 約 30 s；VM 需要約 200 MB 暫存，完成後刪掉
```
2026-12-01 產物（host `~/pi5win_work/gpu_dpi/out/`，全部 sha256 在 `out/SHA256SUMS`）：

| 檔案 | sha256 |
|---|---|
| `release/pi5-graphics/Pi5Graphics.sys` | `d454914236bff5ea999aef7acbcfdcffb42cff08d23e86c99d8bf6b6f316f3c2` |
| `release/pi5-graphics/Pi5D3D.dll` | `75ce5f8951e70dff957ddb4a8302563f2fd3b6ebe9ddfb104151edfb5e961b84` |
| `release/pi5-graphics/pi5graphics.inf` | `8ec0dac6749121414e5bb245a0054718127d1f0b6aa7a9d1ccad69fd69af26f2` |
| `debug/pi5-graphics/Pi5Graphics.sys`（DBG=1） | `5d1b2218a7ff5affdf19b1471d837bfe782eaccef5418754e4d85fe363ac8088` |

未簽章；`tools/install.ps1` 在裝置上用現有的測試憑證（`CN=CM5 Test Driver Signing`）簽 sys/dll 與新 catalog。

## 上機步驟（摘要，詳見設計文件 §4）
```powershell
# 檔案放 C:\pi5setup\gpudpi\（tools\*.ps1 直接放這層，驅動放 pkg\）
powershell -NoProfile -ExecutionPolicy Bypass -File C:\pi5setup\gpudpi\install.ps1 -Dir C:\pi5setup\gpudpi\pkg
powershell -NoProfile -ExecutionPolicy Bypass -File C:\pi5setup\gpudpi\arm.ps1 -TimeoutSec 240   # 印出 token
powershell -NoProfile -ExecutionPolicy Bypass -File C:\pi5setup\gpudpi\capture.ps1
# 全部符合才：
powershell -NoProfile -ExecutionPolicy Bypass -File C:\pi5setup\gpudpi\heartbeat.ps1 -Token <token>
# 結束：
powershell -NoProfile -ExecutionPolicy Bypass -File C:\pi5setup\gpudpi\disarm.ps1
```

## 診斷對照

`HKLM\HARDWARE\Pi5DisplayDiagnostics`（揮發性）：
- `Gate` = {BootGate, EnableAtBoot, Session, Open}
- `Start` stage：10 = 接手 RP1 DPI 成功；9 = DPI 接手失敗（看 Trace）；5 = 走 HDMI 路徑成功；7 = HDMI 找不到 POST
- `Trace`（{Id,Status,A,B}）：199 DPI 沒在跑或位址不是 POST（A=DPI 位址低 32、B=POST 低 32）；200 RP1 map/CHIP_ID/VOCF；201 CTRL 與 DMA 位址；202 DMA 位址 ≠ POST；203 VISIBLE/STRIDE/RGBSZ 不符；204–205 讀回的時序暫存器；206–207 PLL/CLK_DPI；208–209 配置/對映失敗；210 `DMA_READY` 不亮 → 時間制；211 FlagMode 與 PANICS；212–213 HVS L2/PV 遮罩前的值；214 segment 超出 DMA 上限；215 timer 配置失敗；216 flip 等待逾時；217 時序不可用；218 EDID 自我檢查失敗；220 接手完成（寬高、kHz）；221 交還（frames、underflows）
- `HKLM\HARDWARE\Pi5RenderDiagnostics` 的 Pi5Trace 170 = gate 拒絕、171 = segment 上限改成 DPI 上限

`dpi_status.ps1`（`PI5_DISPLAY_STATUS` escape，DPI 時的欄位意義）：`ClockMask`=FlagMode、`Irqs`=frame 數、`Frame`=輪詢次數、`Head/Active`=DMA_ADDR_L/H、`PvControl/PvVideo/PvIntEnable/PvIntStatus`=DPI CTRL/STATUS/IRQ_EN/IRQ_FLAGS、`List[0..9]`=STRIDE, VISIBLE, SYNC, BACK, FRONT, PANICS, QOS, OMASK, underflow 次數, PollUs、`OldHead`=GOP framebuffer 低 32、`OwnHead`=2、`Reserved`=像素時鐘 Hz、`Reserved2`=RP1 CHIP_ID。

## 授權
新檔 `pi5-rp1-dpi.*` 與工具：BSD-2-Clause-Patent（與 damian 驅動一致）。`display/` 其餘檔案保留微軟 KMDOD 範例的 MS-PL 標頭。RP1 DPI 暫存器欄位參考 Linux `rp1_dpi_hw.c`（GPL，只當文件，沒有複製程式碼）。
