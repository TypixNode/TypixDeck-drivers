# CM5 Windows UEFI：RP1 DPI 螢幕當 GOP（2026-11-30）

讓 damian 的 rpi5-uefi 在 TypixDeck 上直接點亮內建 3.2" 1024×768 RGB 屏，並把它當成唯一的
GOP framebuffer 交給 Windows（Basic Display 直接用）。**只寫好程式並編譯通過，還沒上機。**

## 檔案

| 檔案 | 內容 |
|---|---|
| `patches/0001-cm5-v6-sdio2-d0-antenna.patch` | 目前上機版 v6 的 `Peripherals.c` 修改（SDIO2 card-detect、D0 sd2 fsel=1、AON5/6 天線），從 .8 `~/uefi_build` 的 v6 原始碼原樣取出 |
| `patches/0002-rp1-dpi-gop.patch` | 本次 DPI 修改（edk2-platforms 313a891 為基準） |
| `apply_patches.sh` | host：從乾淨的 `~/pi5win_work/uefi_src/rpi5-uefi` 複製一份並套上 0001+0002 |
| `build_host.sh` | host（macOS arm64）上編 TF-A + EDK2，`build_host.sh <樹> <預設模式0/1/2> <輸出.fd>` |
| `rp1dpi_uefi_vars.ps1` | Windows：讀 `Rp1DpiStatus` 診斷、讀／改 `Rp1DpiMode` |

產物（host `~/pi5win_work/cm5/`，sha256 也記在同目錄 `SHA256SUMS_dpi.txt`）：

| 檔案 | 預設模式 | sha256 |
|---|---|---|
| `RPI_EFI_dpi.fd` | 0 = HDMI（DPI 關閉，行為同 v6，多一個設定頁） | `e55b8e682f8ae72dd79da6aae03cc2a8af9299247e65a180e29c1dfe1159f96c` |
| `RPI_EFI_dpi_auto.fd` | 1 = Auto（有 HDMI 螢幕用 HDMI，否則點 DPI 屏） | `f2d367a13cad4360ab6fe2403eaa6d6c97765b019e95abbc072b501c6b6062cb` |

編譯環境：host Mac，Homebrew `aarch64-linux-gnu-gcc` 15.2、`acpica`、`make`(gmake)、`gnu-sed`、`coreutils`，
`-Wall -Werror` 通過。**注意編譯器和 .8 不同**（.8 是 Debian 原生 gcc），同樣原始碼的 v6 在 host 重編為
`~/pi5win_work/dpi/RPI_EFI_v6_hostbuild.fd`（`7f104105…`），也還沒上機。編譯產物每次 sha 不同（內含時間戳）。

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
4. 診斷：揮發性變數 `Rp1DpiStatus`（BS+RT，96 bytes）存初始化走到哪一步和關鍵暫存器快照；螢幕全黑時可在 Windows 用 `rp1dpi_uefi_vars.ps1` 讀（RELEASE 版沒有序列埠 DEBUG 輸出）。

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
   **不碰** GPIO10/11（觸控 I²C）、18（背光）、26/27（觸控 INT 等）。
8. DPI(0x148000)：IMASK=0x3FC×3、SHIFT 輸入 R23/G15/B7（XRGB8888）、輸出 R27/G17/B7、OMASK=0x3F0×3、RGBSZ bpp=3、QOS 同 Linux；
   VISIBLE/SYNC/BACK(含 sync)/FRONT 都是「減一」欄位；CTRL = ARM|AUTO_REPEAT|HIGH_WATER 448|各 porch/sync EN|HSYNC_POL|VSYNC_POL。
   R7..R2→GPIO25..20、G7..G2→GPIO17..12、B7..B2→GPIO9..4。
9. STRIDE=4096、ADDR_HI、ADDR_LO（寫 LO 觸發 DMA）。AUTO_REPEAT 讓 DMA 每幀自己重讀同一塊記憶體，ExitBootServices 後不需要任何驅動，Windows 寫同一塊 framebuffer 就會顯示。

## 未驗證點（上機最可能出問題的地方）

1. **RP1 DMA 讀主記憶體的位址**：假設 RP1 內部 AXI 位址 = PCIe bus 位址 = CPU 實體位址（UEFI 的 inbound 是 identity）。依據是 RP1 xHCI 在 UEFI 下用同樣的位址能動，但 DPI 的 DMA master 沒實測過。錯了的症狀：屏有同步但畫面黑／亂碼，`Rp1DpiStatus` 的 `IRQ_FLAGS` bit1（underflow）、`PANICS` 非零。
2. **PLL_VIDEO / CLK_DPI 設定順序與來源編號**（AUXSRC=2 = pll_video）：依 Linux clk-rp1 的資料表推的，沒有 RP1 datasheet 的這一段。錯了：沒有 PCLK，屏全黑，`PLL CS` bit31 沒鎖或 `CLK_DPI SEL` 為 0，stage 停在 4。
3. **Windows 接手後是否還在刷**：靠 DPI DMA AUTO_REPEAT + RP1 bus master 不被關。依據：Windows 下 RP1 的 USB 透過 ACPI 固定 BAR 在用，表示 BAR／bus master 沒被 pci.sys 動。錯了：UEFI 畫面正常、進 Windows 後凍結或變黑。

其他：PCLK／同步極性、時序照 dts（Linux 實測可用，但 UEFI 版沒對照示波器）；保留記憶體當 framebuffer 給 BasicDisplay 用（Pi 4/5 的 VPU framebuffer 也是 RAM，應該同理）；
換 `.fd` 等於清空 NVRAM（UEFI 變數存在 `RPI_EFI.fd` 檔裡），第一次開機若 ConOut 還沒記錄顯示裝置，UEFI 畫面可能要第二次開機才出現（原版行為）；
從 Windows 改 `Rp1DpiMode`（`-SetMode`）是否能存回 SD 卡未驗證。

## 上機步驟（建議順序）

1. **先在 CM5 IO Board 上換 `RPI_EFI_dpi.fd`**（預設 HDMI），確認 HDMI、Wi‑Fi、USB、開進 Windows 都跟 v6 一樣（同時驗證換了 host 編譯器沒有回歸）。
   Setup 裡應該多一個 Display 頁。
2. CM5 換到 TypixDeck：放 `RPI_EFI_dpi_auto.fd`（或在 IO Board 上先把 Display 設成 Auto 再搬，前提是 NVRAM 有存住）。
   開機看：UEFI logo／開機選單是否出現在 3.2" 屏上 → 進 Windows 後畫面是否持續（Basic Display，1024×768）。
3. 不亮時：Windows 若能連進去（tunnel/ssh/RDP），管理員 PowerShell 跑 `rp1dpi_uefi_vars.ps1` 看 stage 與暫存器；或在 UEFI Shell `dmpstore Rp1DpiStatus`。

換檔方式（PI5BOOT 分割區，FAT）：
```
# 先備份目前的檔（對照 sha256：v5 e65efbcd…、v6 c71d52e6…、原版 7579a7f9…）
copy RPI_EFI.fd RPI_EFI.fd.pre-dpi.bak
copy RPI_EFI_dpi.fd RPI_EFI.fd          # 或 RPI_EFI_dpi_auto.fd
```
回復：把 `RPI_EFI.fd.pre-dpi.bak`（或 host `~/pi5win_work/cm5/RPI_EFI_v6.fd`）複製回 `RPI_EFI.fd`；原版在 `RPI_EFI.fd.v038.bak`。
DPI 屏不亮又沒有 HDMI 可看 Setup 時，直接換回檔案即可（變數跟著檔案一起重置）。在 IO Board 上接 HDMI 螢幕時，Auto 模式會自己走 HDMI。

## 重新編譯
```
ssh <user>@<build-host>
bash <this-dir>/apply_patches.sh            # -> ~/pi5win_work/dpi/rpi5-uefi
bash <this-dir>/build_host.sh ~/pi5win_work/dpi/rpi5-uefi 0 ~/pi5win_work/cm5/RPI_EFI_dpi.fd
bash <this-dir>/build_host.sh ~/pi5win_work/dpi/rpi5-uefi 1 ~/pi5win_work/cm5/RPI_EFI_dpi_auto.fd
```
每次都會刪 `Build/RPi5` 全量重編（約 1 分鐘；EDK2 的 makefile 不追蹤 `-D` 改變）。
也可以在 .8 `~/uefi_build/rpi5-uefi` 套 0002 後 `./build.sh --edk2-flags "-D RP1_DPI_DEFAULT_MODE=1"`（只准編譯）。

## 參考來源與授權
- 自寫程式碼為 BSD-2-Clause-Patent（跟 edk2-platforms 一致）。
- 暫存器位址、欄位、時脈樹、腳位功能號參考 Raspberry Pi Linux `rpi-6.12.y`（GPL-2.0，只當硬體文件，沒有複製程式碼）：
  `drivers/gpu/drm/rp1/rp1-dpi/rp1_dpi_hw.c`、`rp1_dpi_cfg.c`、`rp1_dpi.c`、`drivers/clk/clk-rp1.c`、`drivers/pinctrl/pinctrl-rp1.c`、
  `arch/arm64/boot/dts/broadcom/rp1.dtsi`、`bcm2712.dtsi`（https://github.com/raspberrypi/linux/tree/rpi-6.12.y）。
- UEFI：damian5466/rpi5-uefi 21c5034、edk2-platforms 313a891（`Rp1BusDxe`、`DisplayDxe`、`Bcm2712PciHostBridgeLib`）。
