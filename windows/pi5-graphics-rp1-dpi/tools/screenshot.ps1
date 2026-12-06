# SPDX-License-Identifier: BSD-2-Clause-Patent
# Runs in the interactive session (capture.ps1 schedules it). Saves the
# composed desktop. This proves what DWM rendered, not what the panel shows:
# the panel itself can only be checked by eye or by the DPI_status fields.
param([Parameter(Mandatory)][string]$Path)
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$b = [System.Windows.Forms.SystemInformation]::VirtualScreen
$bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($b.Left, $b.Top, 0, 0, $bmp.Size)
$bmp.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
