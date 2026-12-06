# TypixDeck-drivers

Drivers for TypixDeck (Raspberry Pi CM5 + ESP32-S3).
TypixDeck（Raspberry Pi CM5＋ESP32-S3）用的驅動。

| Directory | What | Status |
|---|---|---|
| [`windows/pi5-graphics-rp1-dpi/`](windows/pi5-graphics-rp1-dpi/) | Windows 11 ARM64 WDDM display driver: Pi 5 V3D GPU rendering onto the built-in 1024×768 RGB DPI panel (RP1 DPI). Patches on top of [damian5466/rpi5-windows-drivers](https://github.com/damian5466/rpi5-windows-drivers), plus install/arm/rollback tools and a desktop "GPU 切換" toggle. / Windows 顯示驅動：V3D 繪圖、輸出到內建 RGB DPI 屏。 | Running on hardware, D3D11 FL 10_0. See [API_SUPPORT.md](windows/pi5-graphics-rp1-dpi/API_SUPPORT.md) |
| [`uefi/rpi5-uefi-rp1-dpi/`](uefi/rpi5-uefi-rp1-dpi/) | UEFI firmware patches for [damian5466/rpi5-uefi](https://github.com/damian5466/rpi5-uefi) (edk2-platforms): RP1 DPI panel as the boot GOP with GPIO18 backlight, CM5 Wi‑Fi SDIO base, BCM2712 DWC2 USB power domain; build and bisect tools. / UEFI 修補：開機畫面直接出在內建 RGB DPI 屏。 | Panel lights up in UEFI and Windows (Basic Display) |

Related repositories / 相關倉庫:

- [TypixNode/rpi-windows-arm64-drivers](https://github.com/TypixNode/rpi-windows-arm64-drivers): generic Pi 5 / CM5 Windows drivers (DWC2 USB host, Wi‑Fi, UEFI patches).
- [TypixNode/TypixDeck-windows-drivers](https://github.com/TypixNode/TypixDeck-windows-drivers): TypixDeck-specific Windows drivers (GT911 touch, STC3117 battery).

History of `windows/pi5-graphics-rp1-dpi/` and `uefi/rpi5-uefi-rp1-dpi/` was imported from the TypixDeck development repository with `git subtree`.
License: [BSD-2-Clause-Patent](LICENSE), the same license as the upstream [damian5466/rpi5-windows-drivers](https://github.com/damian5466/rpi5-windows-drivers) and TianoCore EDK2. Source files carry `SPDX-License-Identifier: BSD-2-Clause-Patent` headers.
授權：BSD-2-Clause-Patent，與上游一致。
