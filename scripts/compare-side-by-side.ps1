# Build a side-by-side critique image: ours on the left, the other app on the right, same height.
# ASCII-only on purpose (Windows PowerShell 5.1 reads BOM-less files as ANSI): all Japanese text
# arrives as parameters. Output images contain third-party screenshots and stay local only.
param(
  [Parameter(Mandatory)][string]$Ours,
  [Parameter(Mandatory)][string]$Theirs,
  [Parameter(Mandatory)][string]$OursTitle,
  [Parameter(Mandatory)][string]$OursSub,
  [Parameter(Mandatory)][string]$TheirsTitle,
  [Parameter(Mandatory)][string]$TheirsSub,
  [Parameter(Mandatory)][string]$Out,
  [int]$Height = 1334
)
Add-Type -AssemblyName System.Drawing
$Ours = [System.IO.Path]::GetFullPath($Ours)
$Theirs = [System.IO.Path]::GetFullPath($Theirs)
$Out = [System.IO.Path]::GetFullPath($Out)
$a = [System.Drawing.Image]::FromFile($Ours)
$b = [System.Drawing.Image]::FromFile($Theirs)
$wa = [int][math]::Round($a.Width * $Height / $a.Height)
$wb = [int][math]::Round($b.Width * $Height / $b.Height)
$gap = 24; $head = 110; $pad = 24
$w = $pad + $wa + $gap + $wb + $pad
$h = $head + $Height + $pad
$bmp = New-Object System.Drawing.Bitmap $w, $h
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.InterpolationMode = 'HighQualityBicubic'
$g.SmoothingMode = 'AntiAlias'
$g.TextRenderingHint = 'AntiAliasGridFit'
$g.Clear([System.Drawing.Color]::FromArgb(245, 245, 245))
$title = New-Object System.Drawing.Font('Yu Gothic', 28, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
$small = New-Object System.Drawing.Font('Yu Gothic', 20, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
$ink = [System.Drawing.Brushes]::Black
$grey = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(70, 70, 70))
$xa = $pad; $xb = $pad + $wa + $gap
$g.DrawString($OursTitle, $title, $ink, $xa, 14)
$g.DrawString($OursSub, $small, $grey, $xa, 62)
$g.DrawString($TheirsTitle, $title, $ink, $xb, 14)
$g.DrawString($TheirsSub, $small, $grey, $xb, 62)
$g.DrawImage($a, $xa, $head, $wa, $Height)
$g.DrawImage($b, $xb, $head, $wb, $Height)
$pen = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(150, 150, 150)), 2
$g.DrawRectangle($pen, $xa, $head, $wa, $Height)
$g.DrawRectangle($pen, $xb, $head, $wb, $Height)
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose(); $a.Dispose(); $b.Dispose()
Write-Output "$Out $w x $h"
