# CM5 Windows UEFI：RP1 DPI 螢幕當 GOP（2026-11-30）

讓 damian 的 rpi5-uefi 在 TypixDeck 上直接點亮內建 3.2" 1024×768 RGB 屏，並把它當成唯一的
GOP framebuffer 交給 Windows（Basic Display 直接用）。**2026-11-30 第二版（v5 基準＋背光）已上機：內建屏在 Windows 下點亮。**
Windows 進桌面後的 GPU 加速顯示驅動在 [`../../windows/pi5-graphics-rp1-dpi/`](../../windows/pi5-graphics-rp1-dpi/)。

## 檔案

| 檔案 | 內容 |
|---|---|
| `patches/0001-cm5-wifi-base-v5.patch` | **CM5 現在跑的 Wi-Fi 修改（cm5wifi v5）**：D0 sd2 fsel=1、SDIO2 cfg（強制 card-detect、CQ_CAP=0x30C8、SD_PIN_SEL=SD）。和 [TypixNode/rpi-windows-arm64-drivers](https://github.com/TypixNode/rpi-windows-arm64-drivers) 的 `uefi/edk2-platforms-cm5-wifi-base.patch` 程式碼相同 |
| `patches/0002-rp1-dpi-gop.patch` | DPI 修改 + GPIO18 背光（edk2-platforms 313a891 + 0001 為基準） |
| `patches/0004-bcm2712-usb-hcd-power.patch` | **2026-12-01**：ReadyToBoot（ACPI 模式）打開 BCM2712 DWC2（ACPI `USB0`/`RPI101A`）的韌體電源域，給 Windows DWC2 驅動用。見下方「DWC2 USB 電源域」。同內容：[TypixNode/rpi-windows-arm64-drivers](https://github.com/TypixNode/rpi-windows-arm64-drivers) `uefi/edk2-platforms-bcm2712-usb-hcd-power.patch` |
| `patches/0003-cm5-v6-antenna-broken-cd.patch` | **選用**的 v6 增量：AON5/6 天線開關、TF 不可移除。CM5 現在沒跑這段，查不到測試紀錄；`apply_patches.sh --antenna` 才套 |
| `apply_patches.sh` | host：從乾淨的 `~/pi5win_work/uefi_src/rpi5-uefi` 複製一份並套 0001(+0003)+0002+0004 |
| `build_host.sh` | host（macOS arm64）上編 TF-A + EDK2，`[BL_PERCENT=..] [USB_HCD=0/1] build_host.sh <樹> <預設模式0/1/2> <輸出.fd>` |
| `rp1dpi_uefi_vars.ps1` | Windows：讀 `Rp1DpiStatus` 診斷（v1 96 bytes／v2 152 bytes 含背光）、讀／改 `Rp1DpiMode` |

產物（host `~/pi5win_work/cm5/`，sha256 也記在同目錄 `SHA256SUMS_dpi.txt`）：

| 檔案 | 內容 | sha256 |
|---|---|---|
| `RPI_EFI_dpi.fd` | v5 基準 + DPI，預設 0 = HDMI（DPI、GPIO18 都不碰，行為應同 v5，多一個設定頁）。版本字串 `21c5034-cm5wifi-dpi0-bl100` | `ef191bc42633414de51a04175b4b13ebcecb8162a2a2845c9783e45c7378b222` |
| `RPI_EFI_dpi_auto.fd` | 同上，預設 1 = Auto（有 HDMI 螢幕用 HDMI，否則點 DPI 屏＋背光）。`21c5034-cm5wifi-dpi1-bl100`。**2026-12-01 起 CM5 上跑的就是這版**（0001+0002） | `c9fd2d32103491747cd19e46324e2c1c9c0f0d47f6fa999e641c8275d092bc4b` |
| `RPI_EFI_dpi_usb.fd` | 2026-12-01：0001+0002+**0004**，預設 HDMI。`21c5034-cm5wifi-dpi0-bl100-usb1`。未上機 | `92724fcb4597609eea2538f4c5297b7e29b5acdfc14c251de86eb14c231d30d9` |
| `RPI_EFI_dpi_auto_usb.fd` | 2026-12-01：0001+0002+**0004**，預設 Auto（= c9fd2d32 那版＋USB 電源域）。`21c5034-cm5wifi-dpi1-bl100-usb1`。未上機 | `37b3fffa9153a3b303d28de16d29606dd3db160fb9c7710fb20e3183ae81ffda` |
| `RPI_EFI_dpi.fd.prev` / `RPI_EFI_dpi_auto.fd.prev` | 第一版（v6 基準、沒有背光），保留對照，**不要用** | `e55b8e68…` / `f2d367a1…` |
| `~/pi5win_work/dpi/RPI_EFI_dpi_force_bl50_compilecheck.fd` | 只驗證 PWM 背光路徑能編譯（模式 2、50 %），不要刷 | `4f7546ca…` |

編譯環境：host Mac，Homebrew `aarch64-linux-gnu-gcc` 15.2、`acpica`、`make`(gmake)、`gnu-sed`、`coreutils`，
`-Wall -Werror` 通過。**注意編譯器和 v5 不同**（v5 是在 .8 上用 Debian 原生 gcc 編的），所以就算原始碼相同，
二進位也不同；host 編譯器的產物都還沒上過機（第一次上機同時驗證這件事）。編譯產物每次 sha 不同（內含時間戳）。

## DWC2 USB 電源域（0004，2026-12-01，只編譯、未上機）

BCM2712 的 DWC2（`usb@480000`，ACPI `USB0` `RPI101A`，FE2.1 hub／內建鍵盤所在）在 VideoCore 韌體的電源域裡，
Windows 開機路徑上沒人打開它（`RPi5.dsc` 沒有 `DwUsbHostDxe`）。0004 在 `RpiPlatformDxe` `OnReadyToBoot`、
`InstallAcpiTables()` 之前（只在 ACPI 模式）打開：

1. `SET_POWER_STATE`（0x00028001）device **3**、on＋wait，再用 `GET_POWER_STATE`（0x00020001）讀回。
2. 讀回不是「on 且存在」才改試新介面 `SET_DOMAIN_STATE`（0x00038030）domain **7**，再 `GET_DOMAIN_STATE`（0x00030030）讀回。
3. 結果寫進揮發性變數 `UsbHcdPowerStatus`（`gRpiPlatformFormSetGuid`，8×UINT32：Version=1、Final（1=開）、
   LegacySetStatus、LegacyGetStatus、LegacyGetState、DomainSetStatus、DomainGetStatus、DomainGetState；
   status 是 EFI_STATUS 低 32 位，例 7 = DEVICE_ERROR、3 = UNSUPPORTED；0xFFFFFFFF = 沒跑這步）。UEFI Shell：`dmpstore UsbHcdPowerStatus`。
4. `RpiFirmwareDxe` 協定尾端加一個開機期 `Property()`（單一 raw tag），前面成員不動。
5. `RPi5.dsc` `DEFINE RPI_USB_HCD_POWER_ON = 1`，只傳給 RpiPlatformDxe；`USB_HCD=0 build_host.sh ...` 可編出不呼叫的版本（版本字串 `-usb0`）。

id 的依據（Linux `rpi-6.12.y`，2026-12-01 抓的原檔在 host `~/pi5win_work/dpi/linux_ref/usbpwr/`）：
- `drivers/pmdomain/bcm/raspberrypi-power.c`：其他域只有在韌體支援新介面時才用 `SET_DOMAIN_STATE`（id = dt index + 1），
  **USB 是唯一固定走舊介面的**：`rpi_init_old_power_domain(..., RPI_POWER_DOMAIN_USB, RPI_OLD_POWER_DOMAIN_USB /*3*/, "USB")`，
  註解是「so that we can turn it on even if the firmware hasn't been updated」，沒有分 SoC。
- `bcm2712-rpi.dtsi`、`bcm2712-rpi-cm5.dtsi`：`&usb { power-domains = <&power RPI_POWER_DOMAIN_USB>; }`（dt index 6）。
  所以 Linux 在 CM5 上開 dwc2 用的就是 0x28001/id 3；TypeX Stack（<lan-ip>）Linux 下 FE2.1 hub 掛 dwc2 能用＝韌體有回應這個呼叫（間接證據）。
- 韌體 wiki Mailbox property interface：device id 3 = USB HCD；Get 0x00020001、Set 0x00028001，state bit0 on、bit1 wait（set）/不存在（get）。
- `bcm2712-ds.dtsi` `usb@480000`：`clocks = <&clk_usb>` 是 480 MHz `fixed-clock`（沒有可開關的時鐘）、`phys = <&usbphy>` 是
  `usb-nop-xceiv`（沒東西要開）、沒有 `resets`；中斷 `GIC_SPI 73 IRQ_TYPE_LEVEL_HIGH`。所以除了電源域不用再做別的。
- 2026-12-01 想在 .38 上用 `vcmailbox` 唯讀查 GET_POWER_STATE(3)，host ping 不到（Host is down），沒查成。

ACPI `USB0`（`Bcm2712Peripherals.asi`）不用改：MMIO 0x10_0048_0000/64 KB、`Interrupt (Level, ActiveHigh) {105}`（= SPI 73+32，和 Linux 一致）、
`_STA 0x0F`、`_CCA 0`（非一致性，對）；沒有 `_DMA`，PIO 模式不需要。日後做 buffer DMA（HCDMA 32 位）時再考慮加限制在 4 GB 以下的 `_DMA`。
不加 `_CID "DWC_OTG"`。

**GT911 ACPI patch（公開 repo `uefi/edk2-platforms-typixdeck-gt911-acpi.patch`）這版沒放**：`gt911touch.inf` 同一個 install section 同時比對
`Root\TypixDeckGt911` 和 `ACPI\TPDK0911`，driver store 裡已經有這個 INF，韌體一出現 `TPD0` 節點 PnP 就會自動綁第二個實例；兩個實例共用
同一個 service 的 `Parameters`（`StartGuard`、`Disable` 是 service 層級，沒辦法只關其中一個），而且都碰 GPIO10/11：root 實例 bit-bang
（`rp1i2c.c` 啟動時若 funcsel 不是 GPIO 就放棄），ACPI 實例經 I2C1 控制器（`PinFunction` 改到 GPIO10/11，會把腳切到 I2C 功能）。
誰先起來決定結果，可能變成觸控掉線、兩個觸控 HID 或 root 版因腳被佔而放棄；驅動 README 自己也寫「換這版韌體前先移除 root 裝置」。
要安全納入：先在 Windows 跑 `install.ps1 -Uninstall`（或只移除 `Root\TypixDeckGt911` 裝置）、確認 SPB 路徑可用，或讓 `TPD0._STA` 由 setup 變數控制、預設 0。

## 基準版本：CM5 上跑的是 v5，不是 v6（2026-11-30 實查）

- 唯讀讀回 CM5 PI5BOOT 的 `RPI_EFI.fd`（sha256 `e2df80b4…`，和 v5 `e65efbcd…`、v6 `c71d52e6…` 都不同），
  備份在 host `~/pi5win_work/dpi/board_readback/`（另有 `config.txt`、`RPI_NV0/1.bin`）。
- 分段比對（`RPi5.fdf`：0–0x1D0000 是 TF-A + 程式碼，0x1D0000–0x1F0000 是變數區）：
  板上檔案的 **0–0x1D0000 和 `RPI_EFI_cm5wifi.fd`（v5）逐位元組相同**，只有變數區不同（差 4252 bytes，全在
  0x1D0064–0x1D113F）；和 v6 差 112 萬 bytes。整檔 sha 不同只是因為韌體把 UEFI 變數寫回了 `.fd` 本身。
- 所以舊 README「目前上機版 v6」是錯的。v5 → v6 的原始碼差異只有 `apply_v6()` 那一段（AON5 高／AON6 低的天線開關、
  CM5 上 TF 設不可移除），Wi-Fi 的三項 SDIO2 修改（fsel、cfg、card-detect）兩版相同；第一版的 0001 和
  「v5 + apply_v6」只差註解。公開 repo README 也寫天線那段「less tested」，Wi-Fi 結果是 base patch 跑出來的。
- 結論：v6 在程式碼上是 v5 的超集，但多出來的天線切換正是 Wi-Fi 射頻路徑，而且沒上過機。這台 CM5 只靠 Wi-Fi
  連線，所以**這版 DPI 改用 v5（板上實際跑的）當基準**，天線那段拆成選用的 0003。
- 參考：Windows 下 `BcmGpioDiagnostics`（RPI1020 uid 1 = AON）讀到 AON5／AON6 都是輸入、讀值 0（v5 把 AON5 設成
  SD card-detect 輸入加上拉；這組欄位的解碼沒驗證過，只當參考）。v6 會改成 AON5 輸出高、AON6 輸出低（Linux
  CM5 的 ant1/ant2 hog = 板載天線）。

## 設計

### 現有顯示路徑（讀碼結論）
- GOP 由 `Platform/RaspberryPi/Drivers/DisplayDxe` 產生，只有一個 handle、一個 GOP。
  Pi 5 上它向 VPU 韌體要 HDMI framebuffer（mailbox `GetFB`），有 EDID 時再用 `Bcm2712Display.c` 自己設 HVS 時序（"native console"）。
- RP1 由 `RpiSiliconPkg/Drivers/Rp1BusDxe` 以 PCI driver 綁定（PCIe2 上 1de4:0001），提供 `RP1_BUS_PROTOCOL`（BAR1 的 CPU 位址）和 `RP1_IO_PROTOCOL`（GPIO funcsel/pull）。USB（RP1 DWC3）就是這樣起來的。
- PCIe inbound 視窗（`Bcm2712PciHostBridgeLib`）：**bus 位址 = CPU 實體位址，0 起 64 GB**；RP1 xHCI 在 UEFI 下的 DMA 也用 CPU 實體位址（`NonCoherentIoMmuDxe` offset 0、上限 3 GB）。所以 DPI DMA 位址直接填 framebuffer 的 CPU 實體位址，配置在 3 GB 以下。Linux 下多了 iommu 和 0x10_0000_0000 偏移，UEFI 下沒有。

### 改了什麼
1. `DisplayDxe/Rp1Dpi.c`（新）：RP1 DPI 驅動。
2. `DisplayDxe.c`：`PrepareConsoleDisplay` 依模式選 HDMI 或 DPI；DPI 成功時走既有的 native-console 路徑（單一 1024×768 模式、32bpp BGRX、WT 快取）。**永遠只裝一個 GOP**，所以 Windows 拿到的 boot framebuffer 一定是看得到的那塊螢幕。
3. 設定：NV 變數 `Rp1DpiMode`（`gRpiPlatformFormSetGuid`，UINT8）：
   - `0 HDMI`：原行為，完全不碰 RP1 的 DPI／GPIO。
   - `1 Auto`：先問 HDMI；只有 HDMI 有 EDID 原生模式才用 HDMI，否則點 DPI 屏。Auto 模式不做 HDMI 的 4 秒等待（慢熱的 USB 供電螢幕可能被判成「沒接」）。
   - `2 RP1 DPI`：強制 DPI；DPI 初始化失敗才退回 HDMI。
   - UEFI Setup：開機按 Esc → Device Manager → Raspberry Pi Configuration → **Display** → Firmware Display Output。
   - 選單「Load defaults」會回到編譯時的預設（`RP1_DPI_DEFAULT_MODE`，dsc `-D` 可改）。
   - System Table Mode = Device Tree 時一律不啟用 DPI（DT 開機會在 ExitBootServices 把 RP1 BAR／bus master 清掉，DMA 還在跑會出事；Linux 自己的 drm-rp1-dpi 會接手）。"Both" 模式會啟用，此時若 Linux 走 DT，drm-rp1-dpi 可能看到 DPI 已在忙（未驗證）。
4. 診斷：揮發性變數 `Rp1DpiStatus`（BS+RT，version 2 = 152 bytes；offset 96 起是背光）存初始化走到哪一步和關鍵暫存器快照；螢幕全黑時可在 Windows 用 `rp1dpi_uefi_vars.ps1` 讀（RELEASE 版沒有序列埠 DEBUG 輸出）。
5. 背光（GPIO18，只在 DPI 路徑、DMA 已啟動之後；HDMI 模式完全不碰）：見下方「背光」。

### 暫存器流程（RP1 BAR1 = `PeripheralBase`）
面板參數取自 `display/device_tree/HD317001C40_1024x768/vc4-kms-dpi-3inch2-1024x768.dts`：
1024×768，HFP 46 / HSYNC 30 / HBP 44，VFP 15 / VSYNC 5 / VBP 15（總 1144×803），53 MHz → 約 57.7 Hz；
-HSYNC -VSYNC +DE，pixelclk-active=0（資料在 PCLK 下降緣送出 → `-CK`），bus format 0x1015 RGB666_1X24_CPADHI。
（注意 dts 裡 `hsync-len = <0x1E>` 註解寫「2」，實際值是 30，Linux 用的也是 30，這裡照 30。）

1. 找 RP1：`gRp1BusProtocolGuid`；沒有就 ConnectController RP1 的 PciIo（必要時遞迴連 root bridge）。
2. 確認 `VIDEO_OUT_CFG`(0x140000)+0x24 == 0x564F4346 "VOCF"，否則放棄。
3. framebuffer：`AllocatePages(MaxAddress 0xBFFFFFFF, EfiReservedMemoryType)` 3 MiB，清零並 clean+invalidate cache。
4. DPI DMA 若在跑先停（清 ARM/AUTO_REPEAT 等 idle），`IRQ_EN=0`。
5. PLL_VIDEO(0x28000) / CLK_DPI(0x1c000+0x10)：依 Linux 驅動同樣的選法：
   fdiv = 53 MHz×2 = 106 MHz（≥100 MHz），VCO = 106×2×⌈500/106⌉ = **1060 MHz**；
   FBDIV_INT=21、FBDIV_FRAC=0x333333（50 MHz XOSC、REFDIV=1）；PRIM DIV1=5、DIV2=2（÷10 → 106 MHz）；
   CLK_DPI AUXSRC=2（pll_video）、DIV_INT=2 → **53.0 MHz**。
   順序：關 CLK_DPI → PWR 全關 → 寫 FBDIV/CS/PRIM → PWR=0（有小數要開 DSM）→ 等 CS.LOCK(bit31) ≤100 ms → 設 CLK_DPI 來源/除數 → 開 ENABLE。
6. VIDEO_OUT_CFG：MEM_PD=VEC、TEST_OVERRIDE=VDAC、SEL=PCLK_INV(bit4)、VDAC_CFG=0、INTE=0。
7. 腳位：`RP1_IO_PROTOCOL.ConfigureGpio` GPIO0–9、12–17、20–25 → funcsel 1（DPI），無上下拉。
   **不碰** GPIO10/11（觸控 I²C）、19、26/27（觸控 INT 等）；GPIO18 在第 10 步。
8. DPI(0x148000)：IMASK=0x3FC×3、SHIFT 輸入 R23/G15/B7（XRGB8888）、輸出 R27/G17/B7、OMASK=0x3F0×3、RGBSZ bpp=3、QOS 同 Linux；
   VISIBLE/SYNC/BACK(含 sync)/FRONT 都是「減一」欄位；CTRL = ARM|AUTO_REPEAT|HIGH_WATER 448|各 porch/sync EN|HSYNC_POL|VSYNC_POL。
   R7..R2→GPIO25..20、G7..G2→GPIO17..12、B7..B2→GPIO9..4。
9. STRIDE=4096、ADDR_HI、ADDR_LO（寫 LO 觸發 DMA）。AUTO_REPEAT 讓 DMA 每幀自己重讀同一塊記憶體，ExitBootServices 後不需要任何驅動，Windows 寫同一塊 framebuffer 就會顯示。
10. 等 40 ms 後開背光（`Rp1DpiBacklightOn`），再寫 `Rp1DpiStatus`。

### 背光（GPIO18）

依據（全部是文件／網表，沒有上機量過）：
- 0720 網表 `hardware/TypixDeck_0720/Netlist_PCB_TypixNode_1_2026-07-20.tel`：`GPIO18`（CN1.49）→ R158（0 Ω）→ `PI_LCD_BL` →
  U70 TPG4899YD（2:1 類比開關）pin 9 → 共用端 pin 8 `LCD_BL` → U55 SY7201ABC pin 4（EN/PWM）；`LCD_BL` 上 R102 100 kΩ 接 3V3、
  R100 下拉 NC。U70 另一邊是 `ESP_LCD_BL`（ESP32-S3 U57.27）。`MUX_SEL`：R105 10 kΩ 下拉、經 R202 由 AW9523 P0_0 控制，
  0 = Pi 側（`docs/claude/io_expander_touch.md`）。
- Linux（`pwm-backlight-3inch2-rp1.dts`）：RP1 PWM0 通道 2（GPIO18 alt3，`pinctrl-rp1.c` 的 PIN(18) 表 a3 = pwm0），
  週期 50000 ns（20 kHz），極性 normal，`default-brightness-level` 15/15 = 255 = 100 %。overlay 註解寫「GPIO18 懸空時背光常亮」。
- `datasheets/SY7201ABC.pdf`：p.2 pin 4「EN/PWM：Enable and dimming control，建議 PWM 頻率 > 20 kHz」；p.3 電氣特性
  EN Rising Threshold VENH 1.5 V（min）、Falling VENL 0.4 V（max）、`EN=0` 時 shutdown 電流 10 µA。
- 結論：**高電位 = 亮（EN 高有效）**，PWM 是調光，Linux 預設 100 %；RP1 3.3 V 輸出高遠高於 1.5 V。

實作（`Rp1Dpi.c`，build-time `RP1_DPI_BACKLIGHT_PERCENT`，dsc DEFINE 預設 100，`build_host.sh` 用 `BL_PERCENT=` 改）：
- `100`（預設，這次的 .fd）：`RP1_IO_PROTOCOL.ConfigureGpio(18, funcsel 5 = GPIO/RIO, 無上下拉, Output, Value=1)`。
  該函式先把 latch 設好再開輸出（`Rp1Io.c`），所以不會先輸出低再拉高。不用 PWM、不碰任何時鐘。
- `1–99`：先 `ConfigurePwm(PWM0, ch2, 50000 ns, 比例, Inverted=FALSE)`，再把 GPIO18 切到 funcsel 3。PWM0 時鐘由 `Rp1Io.c`
  設為 XOSC/1（PWM0 已有別人用且時鐘不同時會回 `EFI_UNSUPPORTED`，此時退回 GPIO 高）。`ConfigurePwm` 是現成 API
  （UEFI 風扇用同一套程式控 PWM1），但 PWM0 這條路沒上過機；只做過編譯檢查（`*_bl50_compilecheck.fd`）。
- `0`：完全不碰 GPIO18（第一版的行為）。
- 只在 DPI 路徑、DMA 啟動之後呼叫；HDMI 模式（含 Auto 判定走 HDMI）完全不碰。結果寫進 `Rp1DpiStatus` v2：
  `BlMode`（0 不碰／1 GPIO 高／2 PWM／3 PWM 失敗改 GPIO 高／4 失敗）、`BlStatus`、GPIO18 CTRL/PAD、RIO OUT/OE/IN、PWM0 暫存器、CLK_PWM0。

沒辦法確認的事：
- **極性**有網表＋SY7201 規格書＋Linux overlay 三方一致，但沒在這塊板子上量過（U70 開關是否真的導通到 Pi 側、R158 是否有焊）。
  若實際不亮，可先 `BL_PERCENT=0` 重編退回不碰 GPIO18 做對照。
- Linux 用 20 kHz，規格書建議「高於 20 kHz」，剛好在邊界；這只影響 PWM 模式，預設的 100 % GPIO 高不涉及。
- GPIO18 在 UEFI 接手前的狀態：RP1 上電預設 pad 拉法沒查到原始資料。若預設下拉（約 50 kΩ 級）對上 R102 100 kΩ 上拉，
  EN 會落在 1 V 左右的不確定區，這就是「沒人驅動時可能不亮」的理由，但沒量過。
- Windows 接手後：沒有驅動碰 RP1 GPIO18 的話，RIO 輸出會一直保持；有 RP1 GPIO 驅動重設腳位則可能變暗。沒驗證。
- 背光和 DPI 資料線 GPIO8/9（B6/B7）、GPIO27 都經過 U70，**`MUX_SEL` 必須是 0（Pi 側）**，這由 ESP32 韌體透過 AW9523 決定；
  面板若需要 SPI 初始化（LCD_CS 接在 ESP32 那邊），也不是 UEFI 做的；這裡沒查證 Linux 下是誰做。UEFI 管不到這兩件事。

## 未驗證點（上機最可能出問題的地方）

1. **RP1 DMA 讀主記憶體的位址**：假設 RP1 內部 AXI 位址 = PCIe bus 位址 = CPU 實體位址（UEFI 的 inbound 是 identity）。依據是 RP1 xHCI 在 UEFI 下用同樣的位址能動，但 DPI 的 DMA master 沒實測過。錯了的症狀：屏有同步但畫面黑／亂碼，`Rp1DpiStatus` 的 `IRQ_FLAGS` bit1（underflow）、`PANICS` 非零。
2. **PLL_VIDEO / CLK_DPI 設定順序與來源編號**（AUXSRC=2 = pll_video）：依 Linux clk-rp1 的資料表推的，沒有 RP1 datasheet 的這一段。錯了：沒有 PCLK，屏全黑，`PLL CS` bit31 沒鎖或 `CLK_DPI SEL` 為 0，stage 停在 4。
3. **Windows 接手後是否還在刷**：靠 DPI DMA AUTO_REPEAT + RP1 bus master 不被關。依據：Windows 下 RP1 的 USB 透過 ACPI 固定 BAR 在用，表示 BAR／bus master 沒被 pci.sys 動。錯了：UEFI 畫面正常、進 Windows 後凍結或變黑。
4. **背光**：見上一節（極性、MUX_SEL、Windows 是否保持）。
5. **host 編譯器**：v5 是 .8 原生 gcc 編的，這版是 host Homebrew gcc 15.2；HDMI 模式的 `RPI_EFI_dpi.fd` 第一次上機就是在驗這個。

其他：PCLK／同步極性、時序照 dts（Linux 實測可用，但 UEFI 版沒對照示波器）；保留記憶體當 framebuffer 給 BasicDisplay 用（Pi 4/5 的 VPU framebuffer 也是 RAM，應該同理）；
從 Windows 改 `Rp1DpiMode`（`-SetMode`）是否能存回 SD 卡未驗證。

## 換 `.fd` 會重置哪些設定

這台的韌體是 `FILE_NVRAM=FALSE` 編的（`uefi_build_cm5_wifi.sh` 直接 `./build.sh`，dsc 預設 FALSE），UEFI 變數存在
`RPI_EFI.fd` 本身的 0x1D0000 變數區（讀回的檔案證實變數區被韌體改寫過）。`config.txt` 的 `initramfs RPI_NV0.bin,RPI_NV1.bin`
是 v0.3.8 發行版留下的，這版不讀那兩個檔。DPI 版同樣是 `FILE_NVRAM=FALSE`，所以換檔 = 變數全部回到預設。

讀回板上變數區（`~/pi5win_work/dpi/board_readback/RPI_EFI.fd.board`，用同目錄 `parse_vars.py <fd>` 解析）逐項對照原始碼預設值：

| 變數 | 板上值 | 預設 | 說明 |
|---|---|---|---|
| `SystemTableMode` | 0 = ACPI | 0（`RPi5.dsc` PCD） | 同預設，Windows 要的 ACPI 模式就是預設 |
| `AcpiSdCompatMode` / `AcpiSdLimitUhs` | 0 / 1 | `BRCMSTB_BAYTRAIL`(0) / TRUE | 同預設 |
| `AcpiPcieEcamCompatMode` / `AcpiPcie32BitBarSpaceSizeMB` | 3 / 0 | NXPMX6_DEN0115(3) / 0 | 同預設 |
| `Pcie1Settings` | Enabled=1, Gen2, 其餘 0 | 同 | 同預設 |
| `DisplayEnableScaledVModes` | 0x20 | 0x20 | 同預設 |
| `ResetDelay` | 3500000 | 0 → 韌體自動設 | `VarBlockServiceDxe` 用檔案存變數時自己寫的，不是人設的 |
| `Timeout` / `PlatformLang` / `Lang` | 5 / en-US / eng | 同 | 同預設 |
| `BootDiscoveryPolicy` | 2 | 2 | 同預設 |
| `Boot0000` UiApp、`Boot0001` "UEFI Generic SD"、`Boot0002` UEFI Shell、`BootOrder`、`Key0000/1`、`ConIn/ConOut/ErrOut`、`MTC`、`MemoryTypeInformation` | — | 開機自動產生 | **沒有** "Windows Boot Manager" 項目：Windows 是走 SD 的可移除媒體預設路徑（`\EFI\BOOT\BOOTAA64.EFI`）開的，BDS 每次開機會自動重建 |

結論：**目前沒有任何手動改過的設定**，換檔後不需要手動補設。這個 firmware 也沒有 RAM 上限（3 GB limit）之類的選項。
唯一的副作用是 `ConOut` 清空：第一次開機 UEFI 畫面可能要第二次開機才出現（原版行為）。`Rp1DpiMode` 會照編譯預設建立。

## DPI 程式自審（對照 Linux rp1-dpi，2026-11-30）

逐項比對 `rp1_dpi_hw.c`、`rp1_dpi_cfg.c`、`rp1_dpi.c`、`clk-rp1.c`、`pinctrl-rp1.c`（host `~/pi5win_work/dpi/linux_ref/`），一致的：
DPI 暫存器 offset（0x00–0x40）、CTRL 位元（ARM/AUTO_REPEAT/HIGH_WATER 448/POL/EN）、四個時序暫存器的「減一」與 back porch 含 sync、
RGB666_1X24_CPADHI 的 OSHIFT(27,17,7)/OMASK 0x3F0、XRGB8888 的 ISHIFT(23,15,7)/IMASK 0x3FC、RGBSZ 只留 BPP、QOS 值、
VIDEO_OUT_CFG 寫法（MEM_PD=VEC、TEST_OVERRIDE=VDAC、SEL 只設 PCLK_INV）、`pixelclk-active=0` → `DRIVE_NEGEDGE` → PCLK_INV、
de-active=1 → DEN_POL=0、PLL_VIDEO 的 offset 與 FBDIV/PRIM 欄位、PRIM 除數選法（10 → 5×2，和 Linux 迴圈同解）、
CLK_DPI 在 VIDEO clocks +0x10/+0x14/+0x1C、aux 父時鐘 index 2 = `pll_video`、clk_dpi 沒有 SRC 欄位（`clk_src_mask` 未設）、
DPI 沒有 reset 線（rp1.dtsi 的 dpi 節點無 `resets`）、腳位群組 = Linux `dpi_18bit_cpadhi_gpio0`。

和 Linux 不同、或可疑但**沒有改**的地方：
1. PLL 重設法：這裡一律 PWR 全關後重寫並寫 `CS = 1`（覆蓋 CS 其他位元）；Linux 只在沒鎖時才重設、CS 用 OR。開機時 PLL_VIDEO 應該沒人用，差異應無影響。
2. `IRQ_EN = 0`、`VIDEO_OUT_CFG.INTE = 0`：Linux 會開 AFIFO_EMPTY/UNDERFLOW/DMA_READY 中斷。假設 IRQ_FLAGS 不受 enable 影響仍會記錄（診斷用），沒驗證。
3. framebuffer 快取：UEFI 端由 `DisplayDxe.SetMode` 把這塊（一般 RAM 配的 EfiReservedMemoryType）設 WT；若 CpuDxe 拒絕，`SetMode` 會失敗（沒驗證）。
   Windows 端怎麼映射 boot framebuffer 不受我們控制；若用 WB 而 RP1 的 PCIe 讀取不 snoop CPU 快取，畫面可能延遲／殘缺。HDMI 的 VPU framebuffer 也是 RAM 且能動，只是旁證。
4. DMA 位址 identity（見未驗證點 1）；Linux 有 0x10_0000_0000 偏移與 iommu。
5. `Rp1DpiLocate` 在 Auto/Force 模式會遞迴 ConnectController 所有 root bridge，比原本 BDS 提早連上其他 PCIe 裝置（只影響 DPI 模式）。
6. `hsync-len` 照 dts 數值 30（dts 註解寫 2，和 Linux 實際用的一致）。

## 上機步驟（建議順序）

1. **先在 CM5 IO Board 上換 `RPI_EFI_dpi.fd`**（預設 HDMI，v5 基準），確認 HDMI、Wi‑Fi、USB、開進 Windows 都跟現在（v5）一樣（同時驗證換了 host 編譯器沒有回歸）。
   Setup 裡應該多一個 Display 頁。Wi-Fi 是這台唯一的遠端連線：這一步最好有人在旁邊、接 HDMI＋鍵盤，失敗時能手動換回檔案。
2. CM5 換到 TypixDeck：放 `RPI_EFI_dpi_auto.fd`（或在 IO Board 上先把 Display 設成 Auto 再搬，前提是 NVRAM 有存住）。
   開機看：UEFI logo／開機選單是否出現在 3.2" 屏上、背光是否亮 → 進 Windows 後畫面是否持續（Basic Display，1024×768）。
3. 不亮時：Windows 若能連進去（tunnel/ssh/RDP），管理員 PowerShell 跑 `rp1dpi_uefi_vars.ps1` 看 stage、暫存器、背光狀態；或在 UEFI Shell `dmpstore Rp1DpiStatus`。
   畫面有內容但黑（手電筒斜照看得到字）＝背光問題：看 `BlMode` 與 GPIO18 RIO；確認 MUX_SEL=0。

換檔方式（PI5BOOT 分割區，FAT）：
```
# 先備份目前的檔。現在板上 RPI_EFI.fd = e2df80b4…（v5 程式碼 e65efbcd… + 韌體寫過的變數區），
# 其他對照：v6 c71d52e6…、原版 7579a7f9…
copy RPI_EFI.fd RPI_EFI.fd.pre-dpi.bak
copy RPI_EFI_dpi.fd RPI_EFI.fd          # 或 RPI_EFI_dpi_auto.fd
```
回復：把 `RPI_EFI.fd.pre-dpi.bak`（或 host `~/pi5win_work/dpi/board_readback/RPI_EFI.fd.board`，同一個檔，含原本的變數）複製回 `RPI_EFI.fd`；
**不要**用 `RPI_EFI_v6.fd` 回復（那不是板上跑過的版本）。原版在 `RPI_EFI.fd.v038.bak`。
DPI 屏不亮又沒有 HDMI 可看 Setup 時，直接換回檔案即可（變數跟著檔案一起重置）。在 IO Board 上接 HDMI 螢幕時，Auto 模式會自己走 HDMI。

0004（USB 電源域）版同樣換檔：板上現在是 c9fd2d32（Auto），先 `copy RPI_EFI.fd RPI_EFI.fd.pre-usb.bak`，再把
`RPI_EFI_dpi_auto_usb.fd` 複製成 `RPI_EFI.fd`（IO Board／HDMI 用 `RPI_EFI_dpi_usb.fd`）；回復就把 `.pre-usb.bak` 複製回去。
換檔一樣會把 UEFI 變數重置成預設（`Rp1DpiMode` 回到編譯預設）。開機後 Setup 首頁版本字串應為 `...-usb1`；
UEFI Shell `dmpstore UsbHcdPowerStatus` 第 2 個 UINT32（Final）= 1 表示電源域已開。DWC2 驅動在 Windows 下第一次碰 MMIO 前先確認這個。

## 重新編譯
```
ssh <user>@<build-host>
S=<this-dir>
bash $S/apply_patches.sh                 # -> ~/pi5win_work/dpi/rpi5-uefi（v5 基準；加 --antenna 會多套 0003）
bash $S/build_host.sh ~/pi5win_work/dpi/rpi5-uefi 0 ~/pi5win_work/cm5/RPI_EFI_dpi.fd
bash $S/build_host.sh ~/pi5win_work/dpi/rpi5-uefi 1 ~/pi5win_work/cm5/RPI_EFI_dpi_auto.fd
BL_PERCENT=60 bash $S/build_host.sh ...  # 背光改 PWM 60 %；BL_PERCENT=0 = 不碰 GPIO18
```
每次都會刪 `Build/RPi5` 全量重編（約 1 分鐘；EDK2 的 makefile 不追蹤 `-D` 改變）。版本字串（SMBIOS／Setup 首頁）是
`21c5034-<cm5wifi|cm5v6>-dpi<模式>-bl<背光%>-usb<0|1>`（2026-12-01 起多 `-usb`；之前的版本沒有），可用來確認板上跑的是哪一版。
2026-12-01 的 `*_usb.fd` 編法：`rm -rf ~/pi5win_work/dpi/rpi5-uefi; apply_patches.sh`，再
`build_host.sh <樹> 0 ~/pi5win_work/cm5/RPI_EFI_dpi_usb.fd`、`build_host.sh <樹> 1 ~/pi5win_work/cm5/RPI_EFI_dpi_auto_usb.fd`。
編之前確認過舊樹的 edk2-platforms 和「乾淨 313a891 + 0001 + 0002」逐檔相同、edk2／non-osi／TF-A 沒改，Build 裡的 fd 就是 c9fd2d32，所以 0004 是疊在 c9fd2d32 的原始碼上。
`build_host.sh` 2026-11-30 修正：`edksetup.sh` 會解析 `$@`，原本把本腳本的參數吃掉、在全新樹上不建 `Conf/`；現在先 `set --`
並預先 export `EDK_TOOLS_PATH`/`CONF_PATH`。
.8 的 `~/uefi_build/rpi5-uefi` 目前套的是 v5 還是 v6 沒有再確認；要在 .8 編，先比對 `Peripherals.c` 有沒有 `CM5PATCH v6`。

## 參考來源與授權
- 自寫程式碼為 BSD-2-Clause-Patent（跟 edk2-platforms 一致）。
- 暫存器位址、欄位、時脈樹、腳位功能號參考 Raspberry Pi Linux `rpi-6.12.y`（GPL-2.0，只當硬體文件，沒有複製程式碼）：
  `drivers/gpu/drm/rp1/rp1-dpi/rp1_dpi_hw.c`、`rp1_dpi_cfg.c`、`rp1_dpi.c`、`drivers/clk/clk-rp1.c`、`drivers/pinctrl/pinctrl-rp1.c`、
  `arch/arm64/boot/dts/broadcom/rp1.dtsi`、`bcm2712.dtsi`（https://github.com/raspberrypi/linux/tree/rpi-6.12.y）。
- UEFI：damian5466/rpi5-uefi 21c5034、edk2-platforms 313a891（`Rp1BusDxe`、`DisplayDxe`、`Bcm2712PciHostBridgeLib`）。

## 0005：USB 電源域改成「檔案觸發、一次性、有記錄」（2026-12-01，未上機）

usb1（0004）上機結果：換檔後第 1、2 次冷開機黑屏（背光亮），第 3 次進 Windows，`UsbHcdPowerStatus` =
`1 0 7 0 0 7 0 0`：舊介面 SET 回 EFI_DEVICE_ERROR（7＝EFI_DEVICE_ERROR 的低 32 位元）、GET 成功但狀態 0（沒開）；
新介面 SET_DOMAIN_STATE(7) 韌體回錯誤碼、GET 成功狀態 0。分析與下一步見 rpi-windows-arm64-drivers
`drivers/usb-dwc2/docs/POWER_EXPERIMENTS.md`。

**重要：換 .fd 會把 NVRAM 洗掉。** 本樹 `FILE_NVRAM = FALSE`，UEFI 變數（含 Windows Boot Manager 開機項、
BootOrder、所有設定）存在 `RPI_EFI.fd` 檔案本身的 0x1d0000–0x1f0000，板上的 c693e2f0 推測就是
c9fd2d32＋存下來的變數。usb1 換檔時這些全部回到預設值，這本身就可能造成前兩次開機異常。之後換檔一律用
`nvram_transplant.py` 把板上現用 .fd 的 NV 區搬到新檔：

```
python3 nvram_transplant.py NEW.fd BOARD_RPI_EFI.fd OUT.fd --reference RPI_EFI_dpi_auto.fd
```

（`--reference` 會先證明板上檔案除了 NV 區之外跟 c9fd2d32 完全相同，不同就拒絕。）

0005 內容（`patches/0005-usb-hcd-power-armed-logged.patch`，疊在 0004 上）：
- ReadyToBoot 時找放 `RPI_EFI.fd` 的 FAT 分割區；**沒有 `USBPWR.ARM` 就什麼都不做**（和 c9fd2d32 行為相同）。
- 有 `USBPWR.ARM`：讀模式數字、**先刪檔並 flush，再碰 mailbox**，所以就算卡死，下次開機也不會再做。
  模式 1＝Linux 作法 SET(3, on) 不帶 wait 位元＋每 10 ms GET 輪詢（最多 50 次）；2＝usb1 作法（on|wait）；
  3＝新介面 SET_DOMAIN_STATE(7)；4＝只讀（兩種 GET，不 SET）。
- 每一步（EFI 狀態、韌體 response word、state、耗時 µs）append 到 `USBPWR.LOG` 並 flush，斷電也留得住；
  `USBPWR.LOG` 存在時，沒 arm 的開機也記一行（看得出是否走到 ReadyToBoot）。
- Windows 端：`usbpwr_arm.ps1 -Boot <PI5BOOT 根目錄> -Mode N` 設定下次開機，`-Show` 看記錄。

| 檔案 | 說明 | SHA256 |
|---|---|---|
| `RPI_EFI_dpi_auto_usb2arm.fd` | 0001+0002+0004+0005，預設 Auto，`21c5034-cm5wifi-dpi1-bl100-usb2arm`。**未上機**；上機前先用 `nvram_transplant.py` 搬板上 NVRAM | `eb1751474431f1adca20397038c21c01e2847043740d2b96df5b91c6aca68684`（搬 NVRAM 前） |
