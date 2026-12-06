# tools/render.ps1 - draws entry.png (1024x1024): the world's news of Saturday 5 December 2026.
# Run from the repository root (reads this file as UTF-8 so accents survive Windows PowerShell 5.1):
#   powershell -NoProfile -ExecutionPolicy Bypass -Command "& ([scriptblock]::Create([IO.File]::ReadAllText('tools\render.ps1',[Text.Encoding]::UTF8))) entry.png out\preview300.png"
param([string]$Out = 'entry.png', [string]$Preview = '')

Add-Type -AssemblyName System.Drawing
$ErrorActionPreference = 'Stop'
$script:Warn = New-Object System.Collections.ArrayList

# ---------------------------------------------------------------- basics
$script:BrushCache = @{}
function C([string]$hex) { [System.Drawing.ColorTranslator]::FromHtml($hex) }
function Br([string]$hex) {
  if (-not $script:BrushCache.ContainsKey($hex)) { $script:BrushCache[$hex] = New-Object System.Drawing.SolidBrush (C $hex) }
  $script:BrushCache[$hex]
}
function Pn([string]$hex, [float]$w = 1) {
  $p = New-Object System.Drawing.Pen ((C $hex), $w)
  $p.StartCap = 'Round'; $p.EndCap = 'Round'; $p.LineJoin = 'Round'
  $p
}
$script:FontCache = @{}
function F([float]$size, [string]$style = 'Regular', [string]$fam = 'Georgia') {
  $k = "$fam|$size|$style"
  if (-not $script:FontCache.ContainsKey($k)) {
    $script:FontCache[$k] = New-Object System.Drawing.Font($fam, $size, [System.Drawing.FontStyle]$style, [System.Drawing.GraphicsUnit]::Pixel)
  }
  $script:FontCache[$k]
}
$script:SF = [System.Drawing.StringFormat]::GenericTypographic.Clone()
$script:SF.FormatFlags = [System.Drawing.StringFormatFlags]::MeasureTrailingSpaces
$script:SF.Trimming = 'None'

function MeasureT([string]$text, $font, [float]$w = 4000) {
  $script:G.MeasureString($text, $font, [int][Math]::Ceiling($w), $script:SF)
}
# Wrapped text in a box; warns when it does not fit. Returns the height used.
function T([string]$text, $font, [string]$hex, [float]$x, [float]$y, [float]$w, [float]$h = 2000, [string]$align = 'Near') {
  $sz = MeasureT $text $font $w
  if ($sz.Height -gt $h + 0.5) { [void]$script:Warn.Add("OVERFLOW h=$([int]$sz.Height)>$([int]$h): $text") }
  $f = $script:SF.Clone(); $f.Alignment = $align
  $script:G.DrawString($text, $font, (Br $hex), ([System.Drawing.RectangleF]::new($x, $y, $w, [Math]::Max($h, $sz.Height))), $f)
  $sz.Height
}
# One line; warns when wider than w.
function T1([string]$text, $font, [string]$hex, [float]$x, [float]$y, [float]$w = 4000, [string]$align = 'Near') {
  $sz = MeasureT $text $font 4000
  if ($sz.Width -gt $w + 0.5) { [void]$script:Warn.Add("TOO WIDE w=$([int]$sz.Width)>$([int]$w): $text") }
  $f = $script:SF.Clone(); $f.Alignment = $align; $f.FormatFlags = $f.FormatFlags -bor [System.Drawing.StringFormatFlags]::NoWrap
  $script:G.DrawString($text, $font, (Br $hex), ([System.Drawing.RectangleF]::new($x, $y, $w, $sz.Height + 2)), $f)
  $sz.Width
}
# Rich text: words between *stars* are the key fact (bold, red); a lone '->' is drawn as an
# arrow from cause to effect. Wraps into w; warns when it needs more than h. Returns the height.
function RichTokens([string]$text) {
  $out = New-Object System.Collections.ArrayList
  $emph = $false
  foreach ($wd in ($text -split ' ')) {
    if ($wd -eq '') { continue }
    if ($wd -eq '->') { [void]$out.Add(@{ k = 'arrow'; sp = $true; e = $false }); continue }
    $first = $true; $buf = ''
    foreach ($ch in $wd.ToCharArray()) {
      if ($ch -eq '*') {
        if ($buf -ne '') { [void]$out.Add(@{ k = 'w'; t = $buf; e = $emph; sp = $first }); $first = $false; $buf = '' }
        $emph = -not $emph
      } else { $buf += $ch }
    }
    if ($buf -ne '') { [void]$out.Add(@{ k = 'w'; t = $buf; e = $emph; sp = $first }) }
  }
  $out
}
function Arrow([float]$x, [float]$y, [float]$w, [string]$hex, [float]$t) {
  $p = Pn $hex $t; $script:G.DrawLine($p, $x, $y, ($x + $w - $t * 1.5), $y); $p.Dispose()
  $hh = $t * 2.2
  $a = [System.Drawing.PointF[]]@([System.Drawing.PointF]::new(($x + $w), $y), [System.Drawing.PointF]::new(($x + $w - $hh * 1.6), ($y - $hh)), [System.Drawing.PointF]::new(($x + $w - $hh * 1.6), ($y + $hh)))
  $script:G.FillPolygon((Br $hex), $a)
}
function RichT([string]$text, [float]$size, [string]$hex, [float]$x, [float]$y, [float]$w, [float]$h = 2000, [string]$style = 'Regular', [string]$estyle = 'Bold', [string]$ehex = '#8e1f1a', [string]$fam = 'Georgia') {
  $fn = F $size $style $fam; $fe = F $size $estyle $fam
  $spw = (MeasureT 'a a' $fn).Width - (MeasureT 'aa' $fn).Width
  $lh = (MeasureT "A`nA" $fn).Height - (MeasureT 'A' $fn).Height
  $arw = $size * 1.55
  $lines = New-Object System.Collections.ArrayList
  $cur = New-Object System.Collections.ArrayList; $cx = 0
  foreach ($t in (RichTokens $text)) {
    $tw = $(if ($t.k -eq 'arrow') { $arw } else { (MeasureT $t.t $(if ($t.e) { $fe } else { $fn })).Width })
    $gap = $(if ($t.sp -and $cur.Count -gt 0) { $spw } else { 0 })
    if ($cur.Count -gt 0 -and $t.sp -and ($cx + $gap + $tw) -gt $w) { [void]$lines.Add($cur); $cur = New-Object System.Collections.ArrayList; $cx = 0; $gap = 0 }
    [void]$cur.Add(@{ tok = $t; x = $cx + $gap; w = $tw })
    $cx += $gap + $tw
  }
  if ($cur.Count) { [void]$lines.Add($cur) }
  $hh = $lines.Count * $lh
  if ($hh -gt $h + 0.5) { [void]$script:Warn.Add("OVERFLOW h=$([int]$hh)>$([int]$h): $text") }
  for ($i = 0; $i -lt $lines.Count; $i++) {
    foreach ($it in $lines[$i]) {
      if ($it.x + $it.w -gt $w + 0.5) { [void]$script:Warn.Add("TOO WIDE in rich text: $text") }
      $ly = $y + $i * $lh
      if ($it.tok.k -eq 'arrow') { Arrow ($x + $it.x + $arw * 0.1) ($ly + $size * 0.6) ($arw * 0.8) $ehex ([Math]::Max(1.1, $size / 8)) }
      else { $script:G.DrawString($it.tok.t, $(if ($it.tok.e) { $fe } else { $fn }), (Br $(if ($it.tok.e) { $ehex } else { $hex })), ($x + $it.x), $ly, $script:SF) }
    }
  }
  $hh
}
# Width of rich text set on one line.
function RichW([string]$text, [float]$size, [string]$style = 'Regular', [string]$estyle = 'Bold', [string]$fam = 'Georgia') {
  $fn = F $size $style $fam; $fe = F $size $estyle $fam
  $spw = (MeasureT 'a a' $fn).Width - (MeasureT 'aa' $fn).Width
  $tot = 0; $n = 0
  foreach ($t in (RichTokens $text)) {
    if ($t.sp -and $n -gt 0) { $tot += $spw }
    $tot += $(if ($t.k -eq 'arrow') { $size * 1.55 } else { (MeasureT $t.t $(if ($t.e) { $fe } else { $fn })).Width })
    $n++
  }
  $tot
}
function Plain([string]$text) { ($text -replace '\*', '') -replace ' -> ', ' xxx ' }
# Largest size between max and min at which text wraps into w x h.
function FitFont([string]$text, [float]$max, [float]$min, [string]$style, [float]$w, [float]$h, [string]$fam = 'Georgia') {
  for ($s = $max; $s -ge $min; $s -= 0.5) {
    $fnt = F $s $style $fam
    $sz = MeasureT $text $fnt $w
    if ($sz.Height -le $h + 0.5) { return $fnt }
  }
  [void]$script:Warn.Add("FIT FAILED at $min px: $text")
  F $min $style $fam
}
function Box([float]$x, [float]$y, [float]$w, [float]$h, [string]$hex) { $script:G.FillRectangle((Br $hex), $x, $y, $w, $h) }
function RBox([float]$x, [float]$y, [float]$w, [float]$h, [float]$r, [string]$hex) {
  $p = New-Object System.Drawing.Drawing2D.GraphicsPath
  $d = 2 * $r
  $p.AddArc($x, $y, $d, $d, 180, 90); $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
  $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90); $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
  $p.CloseFigure(); $script:G.FillPath((Br $hex), $p); $p.Dispose()
}

function Frame([float]$x, [float]$y, [float]$w, [float]$h, [float]$t = 0.8, [string]$hex = '#2a241c') {
  $p = New-Object System.Drawing.Pen ((C $hex), $t); $script:G.DrawRectangle($p, $x, $y, $w, $h); $p.Dispose()
}

# ---------------------------------------------------------------- light and shade helpers
function ACol([int]$a, [string]$hex) { $c = C $hex; [System.Drawing.Color]::FromArgb($a, $c.R, $c.G, $c.B) }
function Shade([string]$hex, [float]$f) {
  # f > 0 lightens toward white, f < 0 darkens toward black
  $c = C $hex
  if ($f -ge 0) { $r = $c.R + (255 - $c.R) * $f; $g = $c.G + (255 - $c.G) * $f; $b = $c.B + (255 - $c.B) * $f }
  else { $k = 1 + $f; $r = $c.R * $k; $g = $c.G * $k; $b = $c.B * $k }
  '#{0:x2}{1:x2}{2:x2}' -f [int]$r, [int]$g, [int]$b
}
function GradRc([float]$x, [float]$y, [float]$w, [float]$h, [string]$top, [string]$bot, [int]$at = 255, [int]$ab = 255) {
  $br = [System.Drawing.Drawing2D.LinearGradientBrush]::new([System.Drawing.RectangleF]::new($x, ($y - 0.5), $w, ($h + 1)), (ACol $at $top), (ACol $ab $bot), [float]90)
  $script:G.FillRectangle($br, $x, $y, $w, $h); $br.Dispose()
}
function GradPg([string]$top, [string]$bot, [float[]]$pts, [int]$at = 255, [int]$ab = 255, [float]$ang = 90) {
  $a = New-Object 'System.Drawing.PointF[]' ($pts.Count / 2)
  $x0 = 1e9; $y0 = 1e9; $x1 = -1e9; $y1 = -1e9
  for ($i = 0; $i -lt $a.Count; $i++) {
    $a[$i] = [System.Drawing.PointF]::new($pts[2 * $i], $pts[2 * $i + 1])
    $x0 = [Math]::Min($x0, $pts[2 * $i]); $x1 = [Math]::Max($x1, $pts[2 * $i]); $y0 = [Math]::Min($y0, $pts[2 * $i + 1]); $y1 = [Math]::Max($y1, $pts[2 * $i + 1])
  }
  $br = [System.Drawing.Drawing2D.LinearGradientBrush]::new([System.Drawing.RectangleF]::new($x0, ($y0 - 0.5), ([Math]::Max(1, $x1 - $x0)), ([Math]::Max(1, $y1 - $y0) + 1)), (ACol $at $top), (ACol $ab $bot), [float]$ang)
  $script:G.FillPolygon($br, $a); $br.Dispose()
}
# Soft radial light: full alpha a at the centre, fading to nothing at the rim.
function Glow([float]$cx, [float]$cy, [float]$rx, [float]$ry, [string]$hex, [int]$a = 160) {
  $p = New-Object System.Drawing.Drawing2D.GraphicsPath; $p.AddEllipse(($cx - $rx), ($cy - $ry), (2 * $rx), (2 * $ry))
  $br = New-Object System.Drawing.Drawing2D.PathGradientBrush($p)
  $br.CenterColor = ACol $a $hex; $br.SurroundColors = [System.Drawing.Color[]]@((ACol 0 $hex))
  $script:G.FillPath($br, $p); $br.Dispose(); $p.Dispose()
}
function AE([float]$x, [float]$y, [float]$w, [float]$h, [string]$hex, [int]$a) { $b = New-Object System.Drawing.SolidBrush (ACol $a $hex); $script:G.FillEllipse($b, $x, $y, $w, $h); $b.Dispose() }
function ABox([float]$x, [float]$y, [float]$w, [float]$h, [string]$hex, [int]$a) { $b = New-Object System.Drawing.SolidBrush (ACol $a $hex); $script:G.FillRectangle($b, $x, $y, $w, $h); $b.Dispose() }

# ---------------------------------------------------------------- scene primitives
# A scene is drawn in units: 100 units tall, $SW units wide (set per box).
function Rc([float]$x, [float]$y, [float]$w, [float]$h, [string]$hex) { $script:G.FillRectangle((Br $hex), $x, $y, $w, $h) }
function E([float]$x, [float]$y, [float]$w, [float]$h, [string]$hex) { $script:G.FillEllipse((Br $hex), $x, $y, $w, $h) }
function Pg([string]$hex, [float[]]$pts) {
  $a = New-Object 'System.Drawing.PointF[]' ($pts.Count / 2)
  for ($i = 0; $i -lt $a.Count; $i++) { $a[$i] = [System.Drawing.PointF]::new($pts[2 * $i], $pts[2 * $i + 1]) }
  $script:G.FillPolygon((Br $hex), $a)
}
function L([string]$hex, [float]$w, [float[]]$pts) {
  $p = Pn $hex $w
  $a = New-Object 'System.Drawing.PointF[]' ($pts.Count / 2)
  for ($i = 0; $i -lt $a.Count; $i++) { $a[$i] = [System.Drawing.PointF]::new($pts[2 * $i], $pts[2 * $i + 1]) }
  $script:G.DrawLines($p, $a); $p.Dispose()
}
function Ring([float]$x, [float]$y, [float]$w, [float]$h, [string]$hex, [float]$pw) { $p = Pn $hex $pw; $script:G.DrawEllipse($p, $x, $y, $w, $h); $p.Dispose() }
function Arc([float]$x, [float]$y, [float]$w, [float]$h, [float]$a0, [float]$sweep, [string]$hex, [float]$pw) { $p = Pn $hex $pw; $script:G.DrawArc($p, $x, $y, $w, $h, $a0, $sweep); $p.Dispose() }
function ST([string]$text, [float]$size, [string]$hex, [float]$x, [float]$y, [string]$style = 'Bold') {
  $f = $script:SF.Clone(); $f.Alignment = 'Center'
  $script:G.DrawString($text, (F $size $style), (Br $hex), ([System.Drawing.RectangleF]::new(($x - 60), $y, 120, ($size * 1.6))), $f)
}

# --- reusable figures (unit coordinates)
function Person([float]$x, [float]$y, [float]$s = 1, [string]$hex = '#2c3e50') {
  AE ($x - 8 * $s) ($y - 1.5 * $s) (16 * $s) (3.5 * $s) '#000000' 70
  # (x,y) = feet centre; about 30*s units tall
  E ($x - 4 * $s) ($y - 30 * $s) (8 * $s) (8 * $s) $hex
  Pg $hex @(($x - 6 * $s), $y, ($x - 5 * $s), ($y - 20 * $s), ($x + 5 * $s), ($y - 20 * $s), ($x + 6 * $s), $y)
}
function Flame([float]$x, [float]$y, [float]$s = 1) {
  Glow $x ($y - 14 * $s) (34 * $s) (30 * $s) '#ff8a2a' 150
  Glow $x ($y - 10 * $s) (16 * $s) (14 * $s) '#fff3b0' 170
  Pg '#e8590c' @(($x - 10 * $s), $y, ($x - 12 * $s), ($y - 14 * $s), ($x - 4 * $s), ($y - 30 * $s), ($x - 2 * $s), ($y - 18 * $s), ($x + 4 * $s), ($y - 36 * $s), ($x + 12 * $s), ($y - 14 * $s), ($x + 10 * $s), $y)
  Pg '#fab005' @(($x - 6 * $s), $y, ($x - 6 * $s), ($y - 10 * $s), ($x - 1 * $s), ($y - 20 * $s), ($x + 3 * $s), ($y - 12 * $s), ($x + 6 * $s), ($y - 20 * $s), ($x + 7 * $s), ($y - 8 * $s), ($x + 6 * $s), $y)
  Glow $x ($y - 6 * $s) (6 * $s) (6 * $s) '#ffffff' 200
}
function Smoke([float]$x, [float]$y, [float]$s = 1, [string]$hex = '#868e96') {
  $pf = @(@(0, -4, 10, 8), @(6, -14, 12, 9), @(15, -26, 14, 10), @(-4, -10, 9, 7), @(12, -36, 16, 11))
  foreach ($q in $pf) {
    Glow ($x + $q[0] * $s) ($y + $q[1] * $s) ($q[2] * 1.6 * $s) ($q[3] * 1.6 * $s) $hex 150
    AE ($x + ($q[0] - $q[2]) * $s) ($y + ($q[1] - $q[3]) * $s) (2 * $q[2] * $s) (2 * $q[3] * $s) $hex 120
    AE ($x + ($q[0] - $q[2] * 0.7) * $s) ($y + ($q[1] - $q[3] * 0.9) * $s) (1.2 * $q[2] * $s) (1.1 * $q[3] * $s) (Shade $hex 0.25) 70
  }
}
function House([float]$x, [float]$y, [float]$w, [float]$h, [string]$wall = '#d9c9a3', [string]$roof = '#8d5a3b') {
  Rc $x ($y - $h) $w $h $wall
  Pg $roof @(($x - 3), ($y - $h), ($x + $w / 2), ($y - $h - $w * 0.45), ($x + $w + 3), ($y - $h))
  Rc ($x + $w * 0.38) ($y - $h * 0.55) ($w * 0.24) ($h * 0.55) '#5c4a3a'
}
function Tower([float]$x, [float]$y, [float]$w, [float]$h, [string]$hex = '#7a8794', [string]$win = '#e9ecef') {
  GradRc $x ($y - $h) $w $h (Shade $hex 0.12) (Shade $hex -0.15)
  Rc ($x + $w * 0.72) ($y - $h) ($w * 0.28) $h (Shade $hex -0.28)
  Rc $x ($y - $h) $w 1.6 (Shade $hex 0.3)
  for ($wy = $y - $h + 5; $wy -lt $y - 6; $wy += 9) { for ($wx = $x + 4; $wx -lt $x + $w - 5; $wx += 8) {
    Glow ($wx + 2) ($wy + 2.5) 5 5 $win 60
    Rc $wx $wy 4 5 $win; Rc $wx ($wy + 3.5) 4 1.5 (Shade $win -0.25) } }
}
function Ship([float]$x, [float]$y, [float]$s = 1, [string]$hull = '#34495e', [string]$deck = '#c0392b') {
  Pg $hull @(($x - 40 * $s), ($y - 10 * $s), ($x + 44 * $s), ($y - 10 * $s), ($x + 36 * $s), $y, ($x - 34 * $s), $y)
  Rc ($x + 18 * $s) ($y - 22 * $s) (14 * $s) (12 * $s) '#ecf0f1'
  Rc ($x - 30 * $s) ($y - 15 * $s) (44 * $s) (5 * $s) $deck
}
function Boat([float]$x, [float]$y, [float]$s = 1, [string]$hex = '#6c4f3d') {
  Pg $hex @(($x - 18 * $s), ($y - 6 * $s), ($x + 18 * $s), ($y - 6 * $s), ($x + 12 * $s), $y, ($x - 12 * $s), $y)
}
function Waves([float]$y, [string]$hex = '#4a90c2', [string]$crest = '#a5d8ff') {
  GradRc 0 $y $script:SW (100 - $y) (Shade $hex 0.12) (Shade $hex -0.35)
  for ($wx = 0; $wx -lt $script:SW; $wx += 16) { Arc $wx ($y + 3) 12 6 180 180 $crest 1.5 }
  for ($wx = 8; $wx -lt $script:SW; $wx += 22) { Arc $wx ($y + 14) 10 4 180 180 (Shade $crest -0.15) 1 }
}
function Plane([float]$x, [float]$y, [float]$s = 1, [string]$hex = '#495057') {
  # nose to the right
  Pg $hex @(($x - 22 * $s), ($y - 2 * $s), ($x + 18 * $s), ($y - 3 * $s), ($x + 24 * $s), $y, ($x + 18 * $s), ($y + 3 * $s), ($x - 22 * $s), ($y + 2 * $s))
  Pg $hex @(($x - 2 * $s), ($y - 2 * $s), ($x - 10 * $s), ($y - 16 * $s), ($x - 5 * $s), ($y - 16 * $s), ($x + 8 * $s), ($y - 2 * $s))
  Pg $hex @(($x - 2 * $s), ($y + 2 * $s), ($x - 10 * $s), ($y + 16 * $s), ($x - 5 * $s), ($y + 16 * $s), ($x + 8 * $s), ($y + 2 * $s))
  Pg $hex @(($x - 22 * $s), ($y - 2 * $s), ($x - 26 * $s), ($y - 9 * $s), ($x - 19 * $s), ($y - 2 * $s))
}
function Missile([float]$x, [float]$y, [float]$ang, [float]$s = 1) {
  $st = $script:G.Save()
  $script:G.TranslateTransform($x, $y); $script:G.RotateTransform($ang)
  Pg '#ffd43b' @((-26 * $s), 0, (-38 * $s), (-3 * $s), (-34 * $s), 0, (-38 * $s), (3 * $s))
  Rc (-24 * $s) (-2.5 * $s) (22 * $s) (5 * $s) '#dee2e6'
  Pg '#c92a2a' @((-2 * $s), (-2.5 * $s), (5 * $s), 0, (-2 * $s), (2.5 * $s))
  $script:G.Restore($st)
}
function Flag([float]$x, [float]$y, [string[]]$stripes, [float]$w = 18, [float]$h = 12, [string]$dir = 'h') {
  L '#495057' 1.2 @($x, ($y + $h + 14), $x, $y)
  $n = $stripes.Count
  for ($i = 0; $i -lt $n; $i++) {
    if ($dir -eq 'h') { Rc ($x + 0.6) ($y + $i * $h / $n) $w ($h / $n + 0.3) $stripes[$i] }
    else { Rc ($x + 0.6 + $i * $w / $n) $y ($w / $n + 0.3) $h $stripes[$i] }
  }
}
function Gavel([float]$x, [float]$y, [float]$s = 1) {
  $st = $script:G.Save(); $script:G.TranslateTransform($x, $y); $script:G.RotateTransform(-30)
  Rc (-2 * $s) (-2 * $s) (30 * $s) (4 * $s) '#8d5a3b'
  Rc (-12 * $s) (-8 * $s) (12 * $s) (16 * $s) '#6b3f24'
  $script:G.Restore($st)
  Rc ($x - 6 * $s) ($y + 14 * $s) (22 * $s) (5 * $s) '#6b3f24'
}
function Columns([float]$x, [float]$y, [float]$w, [float]$h, [string]$hex = '#e9e2d0', [string]$shade = '#c8bfa8') {
  Pg $hex @(($x - 4), ($y - $h), ($x + $w / 2), ($y - $h - 16), ($x + $w + 4), ($y - $h))
  Rc ($x - 4) ($y - $h) ($w + 8) 4 $shade
  for ($cx = $x + 2; $cx -lt $x + $w - 3; $cx += 9) { Rc $cx ($y - $h + 4) 5 ($h - 8) $hex }
  Rc ($x - 6) ($y - 4) ($w + 12) 4 $shade
}
function Chart([float]$x, [float]$y, [float]$w, [float]$h, [float[]]$vals, [string]$hex = '#c92a2a') {
  Rc $x ($y - $h) $w $h '#ffffff'
  L '#ced4da' 0.8 @($x, ($y - $h / 2), ($x + $w), ($y - $h / 2))
  $n = $vals.Count; $pts = @()
  for ($i = 0; $i -lt $n; $i++) { $pts += ($x + 3 + $i * ($w - 6) / ($n - 1)); $pts += ($y - 3 - $vals[$i] * ($h - 6)) }
  L $hex 2.2 $pts
}
function Coin([float]$x, [float]$y, [float]$r, [string]$sym = 'B') {
  E ($x - $r) ($y - $r) (2 * $r) (2 * $r) '#f59f00'
  E ($x - $r * 0.78) ($y - $r * 0.78) (1.56 * $r) (1.56 * $r) '#fcc419'
  ST $sym ($r * 1.1) '#e67700' $x ($y - $r * 0.75)
  Glow ($x - $r * 0.35) ($y - $r * 0.4) ($r * 0.6) ($r * 0.45) '#ffffff' 150
  AE ($x - $r) ($y + $r * 0.86) (2 * $r) ($r * 0.3) '#000000' 50
}
function Ball([float]$x, [float]$y, [float]$r) {
  E ($x - $r) ($y - $r) (2 * $r) (2 * $r) '#ffffff'
  Pg '#212529' @(($x), ($y - $r * 0.45), ($x + $r * 0.43), ($y - $r * 0.14), ($x + $r * 0.27), ($y + $r * 0.36), ($x - $r * 0.27), ($y + $r * 0.36), ($x - $r * 0.43), ($y - $r * 0.14))
  Ring ($x - $r) ($y - $r) (2 * $r) (2 * $r) '#212529' 0.8
}
function Tree([float]$x, [float]$y, [float]$s = 1, [string]$hex = '#2b8a3e') {
  Rc ($x - 1.5 * $s) ($y - 8 * $s) (3 * $s) (8 * $s) '#6b3f24'
  Pg $hex @(($x - 8 * $s), ($y - 7 * $s), $x, ($y - 26 * $s), ($x + 8 * $s), ($y - 7 * $s))
}
function Mountain([float]$x, [float]$y, [float]$w, [float]$h, [string]$hex = '#868e96') {
  GradPg (Shade $hex 0.15) (Shade $hex -0.1) @($x, $y, ($x + $w / 2), ($y - $h), ($x + $w), $y)
  Pg (Shade $hex -0.22) @(($x + $w / 2), ($y - $h), ($x + $w), $y, ($x + $w * 0.62), $y)
}

# Scenes are drawn at 2x into their own bitmap, then printed onto the page through a
# sepia tone matrix that keeps a quarter of the original colour (a hand-tinted plate).
$tone = @(1.0, 0.86, 0.66); $lumW = @(0.299, 0.587, 0.114); $keep = 0.85
$rows = New-Object 'float[][]' 5
for ($i = 0; $i -lt 3; $i++) {
  $r = New-Object 'float[]' 5
  for ($j = 0; $j -lt 3; $j++) { $r[$j] = [float]((1 - $keep) * $lumW[$i] * $tone[$j] + $(if ($i -eq $j) { $keep } else { 0 })) }
  $rows[$i] = $r
}
$rows[3] = [float[]]@(0, 0, 0, 1, 0); $rows[4] = [float[]]@(0.045, 0.03, 0.0, 0, 1)
$script:Sepia = New-Object System.Drawing.Imaging.ImageAttributes
$script:Sepia.SetColorMatrix((New-Object System.Drawing.Imaging.ColorMatrix (, $rows)))
function Scene([float]$x, [float]$y, [float]$w, [float]$h, [scriptblock]$draw, [string]$sky = '#d7e9f5') {
  $k = 2.0
  $dx = [int][Math]::Round($x); $dy = [int][Math]::Round($y); $dw = [int][Math]::Round($w); $dh = [int][Math]::Round($h)
  $bw = [int]($dw * $k); $bh = [int]($dh * $k)
  $sb = New-Object System.Drawing.Bitmap($bw, $bh)
  $g2 = [System.Drawing.Graphics]::FromImage($sb)
  $g2.SmoothingMode = 'AntiAlias'; $g2.TextRenderingHint = 'AntiAlias'; $g2.PixelOffsetMode = 'HighQuality'
  $old = $script:G; $script:G = $g2
  GradRc 0 0 $bw $bh (Shade $sky -0.22) (Shade $sky 0.18)
  $s = $bh / 100.0
  $g2.ScaleTransform($s, $s)
  $script:SW = $bw / $s
  & $draw
  # key light from the top left, then a soft lens vignette
  $g2.ResetTransform()
  GradRc 0 0 $bw ($bh * 0.55) '#fff4dc' '#fff4dc' 46 0
  GradRc 0 ($bh * 0.7) $bw ($bh * 0.3) '#000000' '#000000' 0 55
  $vp2 = New-Object System.Drawing.Drawing2D.GraphicsPath; $vp2.AddEllipse((-0.25 * $bw), (-0.35 * $bh), (1.5 * $bw), (1.7 * $bh))
  $vb2 = New-Object System.Drawing.Drawing2D.PathGradientBrush($vp2)
  $vb2.CenterColor = [System.Drawing.Color]::FromArgb(0, 0, 0, 0); $vb2.SurroundColors = [System.Drawing.Color[]]@([System.Drawing.Color]::FromArgb(120, 15, 8, 0))
  $vb2.FocusScales = [System.Drawing.PointF]::new(0.55, 0.5)
  $g2.FillRectangle($vb2, 0, 0, $bw, $bh); $vb2.Dispose(); $vp2.Dispose()
  $script:G = $old; $g2.Dispose()
  $script:G.DrawImage($sb, [System.Drawing.Rectangle]::new($dx, $dy, $dw, $dh), 0, 0, $bw, $bh, [System.Drawing.GraphicsUnit]::Pixel, $script:Sepia)
  $sb.Dispose()
  Frame $dx $dy $dw $dh 0.7
}

# ---------------------------------------------------------------- world map
$script:Land = @(
  @(-168,66, -156,71, -128,70, -95,72, -78,72, -62,58, -54,48, -66,44, -76,35, -81,26, -84,30, -97,26, -97,20, -87,21, -83,10, -78,8, -86,13, -105,20, -112,29, -118,34, -124,40, -124,48, -133,56, -150,60, -165,60),
  @(-55,60, -44,60, -20,70, -20,82, -60,82, -70,77, -55,70),
  @(-78,8, -60,10, -50,0, -35,-6, -39,-15, -48,-26, -58,-35, -65,-42, -68,-55, -74,-50, -72,-30, -70,-18, -81,-5, -80,2),
  @(-10,36, -9,43, -2,44, -5,48, 2,51, 8,54, 8,57, 5,62, 14,68, 25,71, 45,68, 70,73, 100,77, 140,72, 180,68, 180,65, 160,60, 142,54, 140,46, 130,42, 127,35, 122,40, 120,30, 110,20, 108,12, 103,2, 98,8, 98,16, 92,22, 88,22, 80,15, 77,8, 73,20, 67,25, 57,25, 52,28, 48,30, 56,24, 59,22, 52,16, 43,12, 35,28, 34,32, 36,36, 28,37, 26,40, 23,37, 20,40, 15,38, 12,44, 8,44, 3,42),
  @(-17,21, -17,15, -8,5, 5,5, 9,4, 9,-1, 13,-11, 12,-17, 18,-34, 26,-34, 33,-26, 35,-20, 40,-15, 40,-5, 51,11, 43,12, 32,30, 20,32, 10,37, -6,36, -10,30),
  @(113,-22, 114,-34, 124,-34, 132,-32, 140,-38, 150,-38, 153,-28, 145,-15, 142,-11, 136,-12, 130,-12, 122,-17),
  @(-6,50, -3,58, 0,57, 2,52, -1,50.5), @(44,-12, 50,-15, 47,-25, 43,-22),
  @(130,31, 135,34, 141,38, 142,45, 140,41, 136,36), @(95,5, 106,-6, 102,-4), @(109,1, 118,7, 119,-3, 111,-3),
  @(119,-1, 125,1, 121,-5), @(131,-1, 150,-6, 141,-9), @(172,-34, 178,-38, 175,-41, 168,-46, 172,-41), @(120,22, 122,25, 121,19)
)
function Map([float]$x, [float]$y, [float]$w, [float]$h, $pins) {
  $lon0 = -170; $lon1 = 190; $lat0 = 80; $lat1 = -58
  Box $x $y $w $h '#e9dfc4'
  $gp = Pn '#b9a77e' 0.6; $gp.DashStyle = 'Dot'
  for ($lo = -150; $lo -le 180; $lo += 30) { $gx = $x + ($lo - $lon0) / ($lon1 - $lon0) * $w; $script:G.DrawLine($gp, $gx, $y, $gx, ($y + $h)) }
  for ($la = -30; $la -le 60; $la += 30) { $gy = $y + ($lat0 - $la) / ($lat0 - $lat1) * $h; $script:G.DrawLine($gp, $x, $gy, ($x + $w), $gy) }
  $gp.Dispose()
  $op = Pn '#3b3226' 0.6
  foreach ($poly in $script:Land) {
    $a = New-Object 'System.Drawing.PointF[]' ($poly.Count / 2)
    for ($i = 0; $i -lt $poly.Count; $i += 2) {
      $a[$i / 2] = [System.Drawing.PointF]::new(($x + ($poly[$i] - $lon0) / ($lon1 - $lon0) * $w), ($y + ($lat0 - $poly[$i + 1]) / ($lat0 - $lat1) * $h))
    }
    $script:G.FillPolygon((Br '#cdbb90'), $a); $script:G.DrawPolygon($op, $a)
  }
  $op.Dispose()
  foreach ($p in $pins) {
    $px = $x + ($p.lon - $lon0) / ($lon1 - $lon0) * $w
    $py = $y + ($lat0 - $p.lat) / ($lat0 - $lat1) * $h
    if ($p.ox -or $p.oy) {
      E ($px - 1.5) ($py - 1.5) 3 3 '#1b1712'
      $px += [float]$p.ox; $py += [float]$p.oy
    }
    $r = 6.5
    $pc = $(if ($p.n -le 3) { '#8e1f1a' } else { '#1b1712' })
    E ($px - $r) ($py - $r) (2 * $r) (2 * $r) $pc
    Ring ($px - $r) ($py - $r) (2 * $r) (2 * $r) '#f4ecd8' 1.1
    $fnt = F 9.5 'Regular' 'Franklin Gothic Demi Cond'
    $sz = MeasureT "$($p.n)" $fnt
    $script:G.DrawString("$($p.n)", $fnt, (Br '#f4ecd8'), ($px - $sz.Width / 2), ($py - $sz.Height / 2), $script:SF)
  }
  Frame $x $y $w $h 0.8
}

# ---------------------------------------------------------------- status chips
$script:ChipCol = @{ CONFIRMED = '#245a38'; OFFICIAL = '#1f3f73'; REPORTED = '#8a4b0a'; CLAIM = '#8e1f1a' }
# Status is an ink stamp: an outlined box with a drawn icon and the word, so it never rests on colour alone.
function ChipW([string]$status, [float]$size = 8.5) { (MeasureT $status (F ($size + 1) 'Regular' 'Franklin Gothic Demi Cond')).Width + 11 + $size }
function Chip([string]$status, [float]$xRight, [float]$y, [float]$size = 8.5) {
  $fnt = F ($size + 1) 'Regular' 'Franklin Gothic Demi Cond'
  $w = ChipW $status $size; $h = $size + 5
  $x0 = $xRight - $w
  $col = $script:ChipCol[$status]
  $pn = Pn $col 1.1; $script:G.DrawRectangle($pn, $x0, $y, $w, $h); $pn.Dispose()
  $ic = $size; $r = $ic / 2
  $cx = $x0 + 3 + $r; $cy = $y + $h / 2
  Ring ($cx - $r) ($cy - $r) $ic $ic $col 1
  switch ($status) {
    'CONFIRMED' { $pn = Pn $col ([Math]::Max(1.2, $size / 7)); $script:G.DrawLines($pn, [System.Drawing.PointF[]]@(
                    [System.Drawing.PointF]::new($cx - $r * 0.5, $cy + $r * 0.02), [System.Drawing.PointF]::new($cx - $r * 0.12, $cy + $r * 0.42),
                    [System.Drawing.PointF]::new($cx + $r * 0.52, $cy - $r * 0.4))); $pn.Dispose() }
    default {
      $g = @{ CLAIM = '?'; OFFICIAL = 'i'; REPORTED = '~' }[$status]
      $f = $script:SF.Clone(); $f.Alignment = 'Center'; $f.LineAlignment = 'Center'
      $script:G.DrawString($g, (F ($size - 1) 'Bold'), (Br $col), ([System.Drawing.RectangleF]::new($cx - $r, $cy - $r + 0.3, $ic, $ic)), $f)
    }
  }
  $script:G.DrawString($status, $fnt, (Br $col), ($x0 + 6 + $ic), ($y + 1.6), $script:SF)
  $w
}

# ================================================================ DATA
# Stories, numbers and scenes; sources and date evidence are in tools/stories.md
$Kicker = 'THE WORLD IN ONE DAY'
$Headline = 'Saturday 5 December 2026'
$TopLine = 'Fujian tunnel fire kills 26  ·  Bitcoin crashes below $42,000  ·  Hostages seized at Pakistan mine  ·  US Army executes Fort Hood gunman'
$AlsoTitle = 'ALSO ON SATURDAY 5 DECEMBER'
$MapTitle = 'WHERE IT HAPPENED (PIN = PANEL NUMBER)'
$Legend = [ordered]@{ CONFIRMED = '2+ outlets'; OFFICIAL = 'agency / government data'; REPORTED = 'local or aid tally'; CLAIM = 'unverified, marked as such' }
$Footnote = 'All stories occurred or broke on Saturday 5 December 2026 (in at least one time zone); times UTC. Illustrations are drawn editorial artwork, not photographs. Sources: notes in tools/stories.md.'

# Region hues checked with the dataviz palette validator (all pairs): worst normal-vision dE 16.3, worst protan/deutan dE 7.0 (floor band, so every hue also carries a text label or pin number);
# each keeps white label text at 4.7:1 or more.
$COL = @{ ASIA = '#c0503f'; EUROPE = '#113197'; MIDEAST = '#70530b'; AFRICA = '#124227'; NAMER = '#724fd0'; SAMER = '#812661'; OCEANIA = '#017e9a'; GLOBAL = '#3f4753' }

# ---------------- scenes
$scTunnel = {
  $cx = $script:SW / 2
  GradPg '#5d6e59' '#2f3a2d' @(0, 100, 0, 46, 70, 22, 160, 8, 250, 20, 330, 34, $script:SW, 30, $script:SW, 100)
  GradPg '#6f8067' '#3a4636' @(0, 100, 0, 70, 90, 50, 150, 56, 200, 40, 290, 60, $script:SW, 55, $script:SW, 100)
  Smoke ($cx + 4) 40 1.5 '#55595e'; Smoke ($cx + 30) 18 1.3 '#6b7076'
  Rc ($cx - 52) 36 104 48 '#a39f92'
  Rc ($cx - 52) 36 104 6 '#8a867a'
  E ($cx - 40) 46 80 80 '#141516'
  Glow $cx 80 46 34 '#ff7a1a' 190
  GradRc 0 84 $script:SW 16 '#4a4c50' '#232427'
  Glow $cx 88 90 8 '#ff8a2a' 110
  for ($x = 6; $x -lt $script:SW; $x += 30) { Rc $x 91 14 2 '#e9e3c8' }
  Rc ($cx - 34) 66 42 16 '#8d9196'; Rc ($cx + 8) 68 16 14 '#c0392b'
  Flame ($cx - 8) 84 1.25
  ST 'JIKENG TUNNEL' 6 '#ffffff' $cx 37.5
  # fire engine (right) and ambulance (left)
  Rc ($cx + 86) 70 54 14 '#d63031'; Rc ($cx + 126) 64 14 8 '#d63031'; L '#dfe6e9' 1.5 @(($cx + 90), 66, ($cx + 120), 60)
  E ($cx + 92) 81 8 8 '#222'; E ($cx + 126) 81 8 8 '#222'; E ($cx + 132) 60 5 5 '#4dabf7'; Glow ($cx + 134.5) 62.5 16 12 '#4dabf7' 150
  Rc ($cx - 140) 68 42 16 '#f1f3f5'; Rc ($cx - 124) 71 3 9 '#e03131'; Rc ($cx - 128) 74 11 3 '#e03131'
  E ($cx - 136) 81 8 8 '#222'; E ($cx - 112) 81 8 8 '#222'; E ($cx - 124) 63 5 5 '#4dabf7'; Glow ($cx - 121.5) 65.5 16 12 '#ff4d4d' 140
}
$scBitcoin = {
  $W2 = $script:SW
  foreach ($gy in 18, 38, 58, 78) { L '#e3cfcc' 0.8 @(0, $gy, $W2, $gy) }
  $xs = @(8, 40, 70, 100, 130, 160, 190, 215, 240, 262, 280)
  $ys = @(16, 22, 19, 27, 24, 33, 38, 36, 52, 60, 84)
  $pts = @(); for ($i = 0; $i -lt $xs.Count; $i++) { $pts += $xs[$i] * ($W2 - 90) / 280; $pts += $ys[$i] }
  $area = @(0, 100) + $pts + @(($W2 - 90), 100)
  GradPg '#e8837a' '#fbf3f1' $area 210 30
  L '#c92a2a' 7 $pts; L '#ff8787' 1.2 $pts
  L '#c92a2a' 3 $pts
  L '#868e96' 1 @(0, 84, ($W2 - 90), 84)
  ST '$42,000' 9 '#c92a2a' (($W2 - 90) - 30) 70
  Pg '#c92a2a' @(($W2 - 106), 44, ($W2 - 96), 44, ($W2 - 96), 58, ($W2 - 90), 58, ($W2 - 101), 70, ($W2 - 112), 58, ($W2 - 106), 58)
  Coin ($W2 - 44) 54 28 'B'
  L '#7a4b00' 2 @(($W2 - 50), 27, ($W2 - 40), 45, ($W2 - 52), 58, ($W2 - 38), 81)
}
$scMine = {
  $cx = $script:SW / 2
  Glow 40 10 70 40 '#fff6d5' 200
  GradPg '#d8b47c' '#9c7a48' @(0, 70, 60, 34, 120, 56, 190, 22, 270, 52, 330, 30, $script:SW, 50, $script:SW, 100, 0, 100)
  Pg '#8f6f42' @(190, 22, 270, 52, 230, 52)
  GradRc 0 74 $script:SW 26 '#e2c599' '#b8935f'
  # headframe + sheds
  L '#5c4a3a' 3 @(($cx - 60), 74, ($cx - 44), 30, ($cx - 28), 74); L '#5c4a3a' 2 @(($cx - 54), 52, ($cx - 34), 52)
  E ($cx - 50) 26 12 12 '#5c4a3a'
  ABox ($cx - 16) 74 52 4 '#000000' 60; ABox ($cx + 38) 74 36 3 '#000000' 60
  GradRc ($cx - 20) 56 46 18 '#b3bcc6' '#7d8691'; Pg '#6c757f' @(($cx - 22), 56, ($cx + 3), 46, ($cx + 28), 56)
  GradRc ($cx + 34) 60 34 14 '#d3dae2' '#97a1ab'
  # fence
  for ($x = $cx - 110; $x -lt $cx + 110; $x += 10) { L '#495057' 1 @($x, 84, $x, 72) }
  L '#495057' 1 @(($cx - 110), 74, ($cx + 110), 74); L '#495057' 1 @(($cx - 110), 79, ($cx + 110), 79)
  # smoke and helicopter
  Smoke ($cx + 50) 50 1.1 '#868e96'
  Rc ($cx + 100) 22 30 9 '#3d4a3d'; Rc ($cx + 126) 24 20 3 '#3d4a3d'; L '#212529' 1.5 @(($cx + 92), 19, ($cx + 140), 19); L '#212529' 1 @(($cx + 115), 19, ($cx + 115), 22)
  Person ($cx - 120) 92 0.8 '#4b5320'; Person ($cx - 104) 92 0.8 '#4b5320'; Person ($cx + 120) 92 0.8 '#4b5320'
}
$scKyiv = {
  $W2 = $script:SW
  for ($i = 0; $i -lt 22; $i++) { E (($i * 37) % $W2) ((($i * 53) % 40) + 4) 1.6 1.6 '#c5cbe0' }
  $hs = @(40, 55, 34, 62, 48, 70, 44, 58, 38, 52, 46, 60)
  $x = 0; $k = 0
  while ($x -lt $W2) { $h = $hs[$k % $hs.Count]; Tower $x 100 26 $h '#3c4a63' '#f2d16b'; $x += 30; $k++ }
  Glow ($W2 * 0.55) 48 70 46 '#ff7a1a' 150
  E ($W2 * 0.55 - 22) 30 44 36 '#ff922b'; E ($W2 * 0.55 - 12) 38 24 20 '#ffe066'
  Glow ($W2 * 0.55) 48 14 12 '#ffffff' 210
  Missile ($W2 * 0.55 - 30) 30 35 1.1
  L '#adb5bd' 1 @(10, 2, ($W2 * 0.55 - 58), 14)
}
$scRiyadh = {
  $W2 = $script:SW; $cx = $W2 / 2
  for ($i = 0; $i -lt 18; $i++) { E (($i * 41) % $W2) ((($i * 29) % 36) + 4) 1.5 1.5 '#c5cbe0' }
  Rc 0 86 $W2 14 '#3a3326'
  Pg '#556070' @(($cx - 16), 100, ($cx - 9), 20, ($cx + 9), 20, ($cx + 16), 100)
  Pg '#1e2738' @(($cx - 6), 22, ($cx + 6), 22, ($cx + 4), 40, ($cx - 4), 40)
  Tower ($cx - 80) 100 20 40 '#465163' '#f2d16b'; Tower ($cx + 50) 100 22 34 '#465163' '#f2d16b'; Tower ($cx + 90) 100 18 46 '#465163' '#f2d16b'
  L '#ffd43b' 1.4 @(($cx - 120), 100, ($cx - 90), 60, ($cx - 66), 34)
  Glow ($cx - 66) 33 46 36 '#ff7a1a' 150
  E ($cx - 78) 22 24 22 '#ff922b'; E ($cx - 72) 27 12 12 '#ffe066'
  Glow ($cx - 66) 33 8 8 '#ffffff' 210
  Pg '#ced4da' @(($cx - 30), 20, ($cx - 46), 14, ($cx - 44), 20, ($cx - 46), 26)
}
$scGambia = {
  $W2 = $script:SW; $cx = $W2 / 2
  Rc 0 80 $W2 20 '#c8b28a'
  Rc 0 0 $W2 6 '#ce1126'; Rc 0 6 $W2 1.5 '#ffffff'; Rc 0 7.5 $W2 5 '#0c1c8c'; Rc 0 12.5 $W2 1.5 '#ffffff'; Rc 0 14 $W2 6 '#3a7728'
  $cols = @('#e8c547', '#2f6fb3', '#c0392b', '#3a8a3a')
  for ($i = 0; $i -lt 4; $i++) {
    $dx = $cx - 100 + $i * 50
    Rc $dx 46 34 36 $cols[$i]; E $dx 41 34 10 '#adb5bd'; E ($dx + 12) 42 10 6 '#495057'
    E ($dx + 9) 56 16 16 '#f8f9fa'
  }
  Person ($cx + 120) 86 1.4 '#6d4c41'
  L '#6d4c41' 3 @(($cx + 112), 52, ($cx + 104), 44)
  E ($cx + 100) 40 6 6 '#74c0fc'
}
$scDoha = {
  $W2 = $script:SW; $cx = $W2 / 2
  Rc 0 0 $W2 100 '#3b2f4a'
  Rc ($cx - 90) 8 180 40 '#e9e2f5'
  ST 'DOHA FORUM 2026' 13 '#5b2a86' $cx 14
  ST 'REDEFINING GLOBAL TRUST' 7 '#5b2a86' $cx 32
  Rc ($cx - 110) 58 220 8 '#8a6d3b'
  foreach ($px in -70, -25, 20, 65) { Rc ($cx + $px) 50 22 6 '#dee2e6'; Person ($cx + $px + 11) 58 0.6 '#1b1b1b' }
  for ($r = 0; $r -lt 2; $r++) { for ($x = 6 + $r * 9; $x -lt $W2; $x += 18) { E $x (80 + $r * 10) 12 12 '#18121f'; Rc ($x - 2) (90 + $r * 10) 16 8 '#18121f' } }
}
$scDrone = {
  $W2 = $script:SW; $cx = $W2 / 2
  Waves 60 '#3d7ab3' '#9cc9ef'
  Pg '#6c757d' @(($cx - 34), 54, ($cx + 40), 54, ($cx + 30), 64, ($cx - 30), 64)
  Rc ($cx - 14) 44 24 10 '#868e96'; L '#495057' 1.5 @(($cx - 2), 44, ($cx - 2), 28); E ($cx - 7) 22 10 10 '#ced4da'
  foreach ($bx in 34, ($W2 - 40)) { Boat $bx 66 1.1 '#f1f3f5'; Flag ($bx - 2) 38 @('#239f40', '#ffffff', '#da0000') 16 10 }
  ST '?' 26 '#c92a2a' ($cx + 54) 8
  ST 'IRAN SAYS' 9 '#1d2a44' ($cx - 50) 10
}
$scWaltz = {
  $W2 = $script:SW; $cx = $W2 / 2
  Rc 0 84 $W2 16 '#9fbf8f'
  Rc ($cx - 120) 34 240 50 '#f4f1ea'
  Columns ($cx - 60) 84 120 46 '#fbfaf6' '#d6d2c6'
  Rc ($cx - 14) 60 28 24 '#5c3b23'; E ($cx - 7) 64 14 14 '#d4af37'
  Person ($cx) 62 0.75 '#1d2a44'
  Flag ($cx - 112) 18 @('#b22234', '#ffffff', '#b22234', '#ffffff', '#b22234') 22 14
}
$scFiji = {
  $W2 = $script:SW
  Waves 58 '#2f7fb5' '#a5d8ff'
  E ($W2 * 0.25 - 30) 50 60 16 '#e9d8a6'; Tree ($W2 * 0.25) 58 0.9 '#2f9e44'; Tree ($W2 * 0.25 + 12) 58 0.7 '#2f9e44'
  $pts = @(); for ($x = 0; $x -le $W2; $x += 4) { $a = [Math]::Sin($x / 5) * [Math]::Max(0, 14 - [Math]::Abs($x - $W2 * 0.62) / 8); $pts += $x; $pts += 22 + $a }
  L '#c92a2a' 1.6 $pts
  L '#212529' 1.5 @(($W2 * 0.62), 64, ($W2 * 0.62), 94); Pg '#212529' @(($W2 * 0.62 - 4), 90, ($W2 * 0.62 + 4), 90, ($W2 * 0.62), 98)
  ST '575 km deep' 8 '#ffffff' ($W2 * 0.62 + 34) 74
}
$scGolf = {
  $W2 = $script:SW
  Rc 0 52 $W2 48 '#5aa05a'
  E ($W2 * 0.6 - 60) 60 120 26 '#7cc47c'
  E ($W2 * 0.6) 72 6 3 '#212529'
  L '#495057' 1.5 @(($W2 * 0.6 + 3), 73, ($W2 * 0.6 + 3), 36); Pg '#e03131' @(($W2 * 0.6 + 3), 36, ($W2 * 0.6 + 20), 41, ($W2 * 0.6 + 3), 46)
  Person ($W2 * 0.25) 88 1.2 '#1d2a44'
  L '#adb5bd' 1.5 @(($W2 * 0.25 + 4), 60, ($W2 * 0.25 + 22), 44)
  E ($W2 * 0.38) 40 4 4 '#ffffff'
  Tree 20 56 1 '#2b8a3e'; Tree ($W2 - 20) 56 1.1 '#2b8a3e'
}
$scSemeru = {
  $W2 = $script:SW; $cx = $W2 / 2
  Smoke ($cx - 6) 30 1.6 '#8f8f8f'; Smoke ($cx + 20) 16 1.4 '#a5a5a5'
  Pg '#6b5a4e' @(($cx - 120), 100, ($cx - 14), 36, ($cx + 14), 36, ($cx + 120), 100)
  Pg '#e8590c' @(($cx - 14), 36, ($cx + 14), 36, ($cx + 6), 44, ($cx - 4), 40)
  Rc 0 90 $W2 10 '#7a9a5a'
  House 20 94 22 12; House 50 94 18 10; House ($W2 - 50) 94 22 12
}
$scRecount = {
  $W2 = $script:SW; $cx = $W2 / 2
  Rc 0 70 $W2 30 '#b08d6a'
  Rc ($cx - 150) 58 300 14 '#8d6e4f'
  for ($i = 0; $i -lt 7; $i++) { $px = $cx - 130 + $i * 42; Rc ($px - 12) (46 - ($i % 3) * 4) 24 12 '#ffffff'; Rc ($px - 9) (49 - ($i % 3) * 4) 14 1.5 '#adb5bd'; Person $px 72 0.7 '#2f3e55' }
  Rc ($cx - 22) 18 44 30 '#ffffff'; Rc ($cx - 22) 18 44 6 '#c0392b'; Rc ($cx - 6) 14 12 3 '#343a40'
  ST '71' 12 '#c0392b' $cx 26
}
$scTrain = {
  $W2 = $script:SW
  Rc 0 74 $W2 26 '#8d8d8d'; L '#495057' 2 @(0, 80, $W2, 80); L '#495057' 2 @(0, 88, $W2, 88)
  for ($x = 0; $x -lt $W2; $x += 12) { Rc $x 79 5 10 '#6b5a4e' }
  Pg '#f1f3f5' @(30, 76, 30, 50, ($W2 - 90), 50, ($W2 - 40), 62, ($W2 - 24), 76)
  Rc 30 62 ($W2 - 60) 4 '#c92a2a'
  for ($x = 44; $x -lt $W2 - 110; $x += 22) { Rc $x 54 14 6 '#1c7ed6' }
  Pg '#1c7ed6' @(($W2 - 92), 53, ($W2 - 62), 53, ($W2 - 46), 62, ($W2 - 92), 62)
  foreach ($y in 30, 40, 48) { L '#adb5bd' 1.5 @(0, $y, (24 + $y / 2), $y) }
  ST '400 km/h' 10 '#c92a2a' ($W2 / 2) 20
}
$scFlood = {
  $W2 = $script:SW
  House 30 70 34 22 '#e3d5b8' '#a0522d'; House 110 72 30 20 '#e9dcc2' '#8d5a3b'; House ($W2 - 90) 70 34 22 '#e3d5b8' '#a0522d'
  Tree 80 66 1 '#2b8a3e'; Tree ($W2 - 30) 64 1.1 '#2b8a3e'
  Rc 0 62 $W2 38 '#8a6f4e'
  for ($x = 0; $x -lt $W2; $x += 18) { Arc $x 64 14 6 180 180 '#c7a77d' 1.4 }
  Boat ($W2 / 2) 70 1.1 '#e8590c'; Person ($W2 / 2 - 5) 64 0.5 '#1d2a44'; Person ($W2 / 2 + 6) 64 0.5 '#1d2a44'
  for ($i = 0; $i -lt 14; $i++) { L '#74a9cf' 1 @((($i * 29) % $W2), (($i * 7) % 30), ((($i * 29) % $W2) - 4), ((($i * 7) % 30) + 8)) }
}
$scPeru = {
  $W2 = $script:SW; $cx = $W2 / 2
  Pg '#9c8b70' @(0, 80, 50, 40, 100, 66, 170, 26, 240, 60, 300, 36, $W2, 62, $W2, 100, 0, 100)
  Rc 0 82 $W2 18 '#c8b28a'
  Rc ($cx - 40) 44 60 40 '#f8f9fa'; Rc ($cx - 40) 44 20 40 '#d91023'; Rc ($cx) 44 20 40 '#d91023'
  Rc ($cx - 16) 40 12 4 '#343a40'
  E ($cx + 46) 46 30 30 '#ffffff'; Ring ($cx + 46) 46 30 30 '#c92a2a' 3; L '#c92a2a' 3 @(($cx + 51), 71, ($cx + 71), 51)
  Rc ($cx + 57) 52 8 18 '#7a4b2a'; Rc ($cx + 59) 48 4 5 '#7a4b2a'
}
$scFortHood = {
  $W2 = $script:SW; $cx = $W2 / 2
  Rc 0 78 $W2 22 '#c9b48a'
  Rc 0 62 $W2 16 '#a8b59a'
  Rc ($cx - 110) 48 70 30 '#d8cfbd'; Rc ($cx - 104) 56 12 8 '#5c6b7a'; Rc ($cx - 84) 56 12 8 '#5c6b7a'; Rc ($cx - 64) 56 12 8 '#5c6b7a'
  Rc ($cx - 20) 30 112 26 '#3f4a3c'
  ST 'FORT HOOD' 12 '#f1e3b5' ($cx + 36) 33
  ST 'KILLEEN, TEXAS' 6.5 '#f1e3b5' ($cx + 36) 47
  Rc ($cx - 14) 56 4 24 '#3f4a3c'; Rc ($cx + 82) 56 4 24 '#3f4a3c'
  L '#6c757d' 2 @(($W2 - 30), 80, ($W2 - 30), 10)
  Flag ($W2 - 29) 28 @('#b22234', '#ffffff', '#b22234', '#ffffff', '#b22234') 22 14
}
$scGuanare = {
  $W2 = $script:SW; $cx = $W2 / 2
  Rc 0 84 $W2 16 '#cfc6b4'
  Rc ($cx - 70) 44 140 40 '#f3efe6'
  Pg '#d9cfbd' @(($cx - 78), 46, $cx, 22, ($cx + 78), 46)
  Rc ($cx + 74) 8 20 76 '#ece6da'; Rc ($cx + 79) 14 10 10 '#8d7b5f'
  L '#8d7b5f' 2 @(($cx + 84), 8, ($cx + 84), 0); L '#8d7b5f' 2 @(($cx + 80), 3, ($cx + 88), 3)
  Rc ($cx - 12) 56 24 28 '#8d5a3b'; E ($cx - 12) 50 24 14 '#8d5a3b'
  for ($x = 8; $x -lt $W2; $x += 13) { Person $x 96 0.55 '#2b2d42' }
  Flag 14 22 @('#ffcc00', '#00247d', '#cf142b') 24 15
  L '#6c757d' 1.5 @(13, 84, 13, 20)
  ST 'LIBERTAD!' 10 '#cf142b' ($cx - 100) 50
}
$scPlaceholder = { Rc 0 0 $script:SW 100 '#e9ecef' }

# ---------------- stories (1-3 lead panels, 4-13 small panels)
$Stories = @(
  @{ n = 1; col = $COL.ASIA; top = $true; banner = 'BIGGEST STORY'; label = 'ASIA / CHINA  -  DISASTER'
     head = 'Truck fire in a Fujian highway tunnel killed *26 people*'
     detail = 'A truck caught fire in the Jikeng tunnel near Ningde at local midnight -> *26 dead*, CCTV said on Saturday.'
     why = 'The highest death toll of any event reported on Saturday.'
     src = 'CCTV via Reuters, AFP, AP'; status = 'CONFIRMED'; scene = $scTunnel; sky = '#2c3a57' },
  @{ n = 2; col = $COL.GLOBAL; top = $true; banner = 'ECONOMY'; label = 'GLOBAL  -  MARKETS'
     head = 'Bitcoin crashed below *$42,000*, its lowest level since early 2024'
     detail = 'A flash crash hit at 23:05 UTC (Saturday in Asia) -> *about $3.6 billion* of leveraged bets liquidated.'
     why = 'Bitcoin is now about 65% below its October 2025 record high.'
     src = 'Yahoo Finance, Bitcoin.com, CoinGlass'; status = 'CONFIRMED'; scene = $scBitcoin; sky = '#fbf3f1' },
  @{ n = 3; col = $COL.ASIA; top = $true; banner = $null; label = 'ASIA / PAKISTAN  -  SECURITY'
     head = 'Gunmen seized *foreign hostages* at Barrick''s Reko Diq mine camp'
     detail = 'Separatists attacked the copper-gold camp in Balochistan -> *hostages taken*, at least 2 of them Australian.'
     why = 'Reko Diq is one of the world''s largest untapped copper-gold deposits.'
     src = 'Reuters, AFP, Al Jazeera, Geo'; status = 'CONFIRMED'; scene = $scMine; sky = '#f3dfbf' },
  @{ n = 4; col = $COL.EUROPE; label = 'EUROPE / UKRAINE  -  WAR'
     head = 'Russian missiles hit Kyiv overnight, injuring *5 people*'
     detail = 'Strikes on Darnytskyi district -> *5 hurt*; a 5th straight day of attacks.'
     src = 'Ukrinform, Kyiv Post'; status = 'CONFIRMED'; scene = $scKyiv; sky = '#1f2a44' },
  @{ n = 5; col = $COL.MIDEAST; label = 'MIDEAST / SAUDI  -  CONFLICT'
     head = 'Saudi air defences *downed* a Houthi drone aimed at Riyadh'
     detail = 'A 3rd night of Houthi attacks -> *drone downed, no casualties*.'
     src = 'Arab News, TASS'; status = 'CONFIRMED'; scene = $scRiyadh; sky = '#202a40' },
  @{ n = 6; col = $COL.AFRICA; label = 'AFRICA / GAMBIA  -  ELECTION'
     head = 'Gambians voted for president by dropping *marbles* in drums'
     detail = 'Polls shut at 17:00 GMT -> *marbles counted*; Barrow sought a 3rd term.'
     src = 'AP, AFP, Al Jazeera'; status = 'CONFIRMED'; scene = $scGambia; sky = '#fdf3dc' },
  @{ n = 7; col = $COL.MIDEAST; label = 'MIDEAST / IRAN  -  CONFLICT'
     head = 'Iran''s Guards *said* they seized a US unmanned vessel overnight'
     detail = 'No location given -> *no US comment by midday*: a claim only.'
     src = 'Reuters, Mehr, Iran Intl'; status = 'CLAIM'; scene = $scDrone; sky = '#dbe7f0' },
  @{ n = 8; col = $COL.NAMER; top = $true; label = 'N. AMERICA / USA  -  JUSTICE'
     head = 'An Army firing squad *executed* Fort Hood gunman Nidal Hasan'
     detail = 'He killed 13 at Fort Hood in 2009 -> *first military execution since 1961*.'
     src = 'NBC News, The Hill, WaPo'; status = 'CONFIRMED'; scene = $scFortHood; sky = '#d6e4ee' },
  @{ n = 9; col = $COL.OCEANIA; label = 'OCEANIA / NZ  -  POLITICS'
     head = 'Recount kept Wairarapa for NZ Labour, by just *71 votes*'
     detail = 'A judge''s hand recount -> *McAnulty''s margin cut from 81 to 71*.'
     src = 'RNZ, 1News'; status = 'CONFIRMED'; scene = $scRecount; sky = '#e7dccb' },
  @{ n = 10; col = $COL.ASIA; label = 'ASIA / CHINA  -  TECH'
     head = 'China finalised the design of its *400 km/h* CR450 train'
     detail = 'Billed as the world''s fastest; a prototype reached *453 km/h*.'
     src = 'Xinhua, CGTN'; status = 'CONFIRMED'; scene = $scTrain; sky = '#dcecf7' },
  @{ n = 11; col = $COL.ASIA; label = 'ASIA / INDONESIA  -  VOLCANO'
     head = 'Mount Semeru erupted *six times*, with ash up to 1 km'
     detail = 'A pyroclastic flow ran *about 5 km*; alert level III (Java).'
     src = 'JawaPos, Sarawak Tribune'; status = 'CONFIRMED'; scene = $scSemeru; sky = '#dfe9ef' },
  @{ n = 12; col = $COL.MIDEAST; label = 'MIDEAST / QATAR  -  DIPLOMACY'
     head = 'Doha Forum opened; Qatar vowed not to give up on *mediation*'
     detail = 'Iran war disrupted Hormuz -> *Guterres urged free passage*.'
     src = 'Euronews, TRT, Doha News'; status = 'CONFIRMED'; scene = $scDoha; sky = '#e9e2f5' },
  @{ n = 13; col = $COL.SAMER; label = 'S. AMERICA / VENEZUELA  -  POLITICS'
     head = 'Machado and Gonzalez attended *Mass together* in Guanare'
     detail = 'The bishop called for *free elections* as rival crowds chanted.'
     src = 'AP, CNN en Espanol'; status = 'CONFIRMED'; scene = $scGuanare; sky = '#dcecf7' }
)

$Numbers = @(
  @{ fig = '26'; lbl = 'lives lost in the Jikeng tunnel fire, Fujian'; ref = 1 },
  @{ fig = '$42k'; lbl = 'bitcoin low, the lowest since early 2024'; ref = 2 },
  @{ fig = '1961'; lbl = 'year of the previous US military execution'; ref = 8 },
  @{ fig = '5'; lbl = 'people hurt as missiles hit Kyiv overnight'; ref = 4 },
  @{ fig = '1.15m'; lbl = 'Gambians registered to vote'; ref = 6 },
  @{ fig = '71'; lbl = 'votes that kept Wairarapa for NZ Labour'; ref = 9 }
)

$Also = @(
  @{ tag = 'NZ'; text = 'Heat hit 31C; 4,000+ lightning strikes in the south'; src = 'RNZ, 1News' },
  @{ tag = 'AUSTRALIA'; text = 'Niemann led the Australian Open golf by 4 shots'; src = 'ABC, AP' },
  @{ tag = 'ENGLAND'; text = 'Chelsea beat 10-man Liverpool 3-0 at Stamford Bridge'; src = 'NBC Sports, TNT' },
  @{ tag = 'S KOREA'; text = 'SUV hit 3 children at a Geoje campsite -> *girl, 6, died*'; src = 'JoongAng, SBS' },
  @{ tag = 'S KOREA'; text = 'Seoul said Mercosur trade talks will resume after 5 yrs'; src = 'Korea Times, SED' },
  @{ tag = 'CHINA'; text = 'UNESCO heritage session closed in Xiamen; 60 listed'; src = 'Xinhua, UNESCO' },
  @{ tag = 'VIETNAM'; text = 'Gas blast collapsed a Saigon eatery; 6 hurt'; src = 'VnExpress, Thanh Nien' },
  @{ tag = 'USA'; text = 'Trump named UN envoy Mike Waltz press secretary'; src = 'ABC News, DPA' },
  @{ tag = 'USA'; text = 'Georgia and Indiana won the last SEC and Big Ten title games'; src = 'CBS Sports, AJC' },
  @{ tag = 'ITALY'; text = 'About 10,000 marched in Rome for public healthcare'; src = 'ANSA, La Capitale' },
  @{ tag = 'UAE'; text = 'Hadjar took his first F1 pole for the Abu Dhabi GP'; src = 'F1.com, The Race' },
  @{ tag = 'IRAN'; text = 'Army said the F-16 lost near Hormuz was friendly fire'; src = 'TASS, Mehr' },
  @{ tag = 'MALAYSIA'; text = 'Monsoon floods spread to Terengganu and Kelantan'; src = 'Bernama, The Star' },
  @{ tag = 'QATAR'; text = 'Hormuz disruption -> *North Field expansion delayed*'; src = 'Reuters, Bus. Std' },
  @{ tag = 'PERU'; text = 'Sunday runoffs -> *48-hour alcohol ban* began'; src = 'El Peruano, Infobae' },
  @{ tag = 'UKRAINE'; text = 'Drones -> *energy sites hit* in Dnipropetrovsk, Mykolaiv'; src = 'Ukrinform, LB.ua' })

$Pins = @(
  @{ n = 1; lon = 119.6; lat = 27.1; col = $COL.ASIA },
  @{ n = 3; lon = 66.0; lat = 28.5; col = $COL.ASIA; ox = 6; oy = 7 },
  @{ n = 4; lon = 30.5; lat = 50.4; col = $COL.EUROPE },
  @{ n = 5; lon = 46.7; lat = 24.7; col = $COL.MIDEAST; ox = -6; oy = 6 },
  @{ n = 6; lon = -16.6; lat = 13.4; col = $COL.AFRICA },
  @{ n = 7; lon = 56.3; lat = 26.6; col = $COL.MIDEAST; ox = 7; oy = -7 },
  @{ n = 8; lon = -97.7; lat = 31.1; col = $COL.NAMER },
  @{ n = 9; lon = 175.5; lat = -41.1; col = $COL.OCEANIA },
  @{ n = 10; lon = 116.4; lat = 39.9; col = $COL.ASIA },
  @{ n = 11; lon = 112.9; lat = -8.1; col = $COL.ASIA },
  @{ n = 12; lon = 51.5; lat = 25.3; col = $COL.MIDEAST; ox = -8; oy = -9 },
  @{ n = 13; lon = -69.7; lat = 9.0; col = $COL.SAMER }
)

$Excluded = 'Papua riots toll (Fri 4 Dec) · Yoon sentence cut to 23 yrs (Fri 4 Dec) · Bolton jailed 6 months (Fri 4 Dec) · US jobs report (Fri 4 Dec) · Nvidia late filing (Fri 4 Dec) · Sarov nuclear-centre blast (Thu 3 Dec) · US F-16 down near Hormuz (Fri 4 Dec) · Tunisia migrant boat (Fri 4 Dec) · Ethiopia presidential system vote (Thu 3 Dec) · DR Congo accuses Rwanda (Fri 4 Dec) · Doha mediation declaration (Fri 4 Dec)'


# ================================================================ COMPOSE
$W = 1024; $H = 1024
$bmp = New-Object System.Drawing.Bitmap($W, $H, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
$script:G = [System.Drawing.Graphics]::FromImage($bmp)
$G = $script:G
$G.SmoothingMode = 'AntiAlias'
$G.TextRenderingHint = 'AntiAlias'
$G.InterpolationMode = 'HighQualityBicubic'
$G.PixelOffsetMode = 'HighQuality'

# ---- old-newspaper palette and faces
$INK = '#1b1712'; $SUB = '#4d4337'; $PAGE = '#e8ddc3'; $PAPER = '#f4ecd8'; $PAPER2 = '#eee3c8'; $RED = '#8e1f1a'; $RULE = '#2a241c'
$COND = 'Franklin Gothic Demi Cond'; $BLACK = 'Old English Text MT'; $DISP = 'Bodoni MT Black'; $HEADF = 'Century Schoolbook'
Box 0 0 $W $H $PAGE
function HRule([float]$y, [float]$t = 1, [float]$x0 = 12, [float]$x1 = 1012) { Box $x0 $y ($x1 - $x0) $t $RULE }

# ---- masthead
$Tag = "$($Stories.Count + $Also.Count) SOURCED STORIES"
HRule 4 1.6; HRule 7.5 0.6
Frame 12 12 182 33 0.7
[void](T1 $Tag (F 11 'Regular' $COND) $INK 12 14.5 182 'Center')
[void](T1 ("$($Stories.Count) DRAWN SCENES  " + [char]0x00B7 + "  ALL TIMES UTC") (F 9.5 'Regular' $COND) $SUB 12 30 182 'Center')
Frame 830 12 182 33 0.7
[void](T1 'One Saturday, told through' (F 10.5 'Italic') $INK 830 14.5 182 'Center')
[void](T1 'the people who lived it' (F 10.5 'Italic') $INK 830 29 182 'Center')
[void](T1 'The World in One Day' (F 37 'Regular' $BLACK) $INK 200 5 624 'Center')
HRule 48 0.6; HRule 50.5 1.6
[void](T1 $Headline (F 34 'Regular' $DISP) $INK 12 51.5 1000 'Center')
HRule 91 0.6
$lbl = 'TOP STORIES:  '
$lf = F 11.5 'Bold'; $tf = F 11.5 'Regular'
$lw = (MeasureT $lbl $lf).Width; $tw = (MeasureT $TopLine $tf).Width
$sx = [Math]::Max(14, 512 - ($lw + $tw) / 2)
[void](T1 $lbl $lf $RED $sx 94.5)
[void](T1 $TopLine $tf $INK ($sx + $lw) 94.5 (1010 - $sx - $lw))
HRule 109 1.6; HRule 111.8 0.6

# ---- numbers strip
$ny = 116
[void](T1 'THE DAY IN NUMBERS' (F 10.5 'Regular' $COND) $RED 12 ($ny - 1))
HRule ($ny + 13) 0.6
$cw = 1000 / 6
for ($i = 0; $i -lt $Numbers.Count; $i++) {
  $n = $Numbers[$i]
  $cx = 12 + $i * $cw
  if ($i -gt 0) { Box $cx ($ny + 17) 0.7 32 $RULE }
  $fw = T1 $n.fig (F 21 'Regular' $DISP) $INK ($cx + 6) ($ny + 17) 90
  [void](T $n.lbl (F 9.5 'Regular') $INK ($cx + 11 + $fw) ($ny + 18) ($cw - 32 - $fw) 34)
  E ($cx + $cw - 18) ($ny + 17) 13 13 $INK
  [void](T1 "$($n.ref)" (F 9 'Regular' $COND) $PAPER ($cx + $cw - 18) ($ny + 17.6) 13 'Center')
}
HRule ($ny + 53) 1.2

# ---- panels
function PanelFrame([float]$x, [float]$y, [float]$w, [float]$h, $s) {
  Box $x $y $w $h $PAPER
  if ($s.top) { Frame ($x + 1) ($y + 1) ($w - 2) ($h - 2) 2.4 $RED } else { Frame $x $y $w $h 0.9 }
}
function LabelBand($s, [float]$x, [float]$y, [float]$w, [float]$bh, [float]$fs) {
  if ($s.top -and -not $s.banner) {
    Box $x $y $w $bh $RED
    E ($x + 4) ($y + ($bh - $fs - 4) / 2) ($fs + 4) ($fs + 4) $PAPER
    [void](T1 "$($s.n)" (F ($fs - 0.5) 'Regular' $COND) $RED ($x + 4) ($y + ($bh - $fs - 4) / 2 + 2) ($fs + 4) 'Center')
    [void](T1 (($s.label -replace '  -  ', ('  ' + [char]0x2014 + '  ')) + '   ' + [char]0x2022 + '  TOP STORY') (F ($fs + 0.5) 'Regular' $COND) $PAPER ($x + $fs + 12) ($y + ($bh - $fs) / 2 - 2) ($w - $fs - 16))
    return
  }
  E ($x + 4) ($y + ($bh - $fs - 4) / 2) ($fs + 4) ($fs + 4) $INK
  [void](T1 "$($s.n)" (F ($fs - 0.5) 'Regular' $COND) $PAPER ($x + 4) ($y + ($bh - $fs - 4) / 2 + 2) ($fs + 4) 'Center')
  $lab = $s.label -replace '  -  ', ('  ' + [char]0x2014 + '  ')
  [void](T1 $lab (F ($fs + 0.5) 'Regular' $COND) $RED ($x + $fs + 12) ($y + ($bh - $fs) / 2 - 2) ($w - $fs - 16))
  Box ($x + 4) ($y + $bh - 0.5) ($w - 8) 0.7 $RULE
}
function Footer($s, [float]$x, [float]$y, [float]$w, [float]$fs) {
  $cwid = Chip $s.status ($x + $w - 6) $y $fs
  [void](T1 $s.src (F ($fs + 0.5) 'Italic') $SUB ($x + 7) ($y + 1.5) ($w - $cwid - 18))
}
function LeadPanel($s, [float]$x, [float]$y, [float]$w, [float]$h) {
  PanelFrame $x $y $w $h $s
  $cy = $y
  if ($s.banner) {
    Box $x $cy $w 20 $RED
    [void](T1 ('HEADLINE  ' + [char]0x2022 + '  ' + $s.banner) (F 13.5 'Regular' $COND) $PAPER ($x + 8) ($cy + 1.5) ($w - 16))
    $cy += 20
  }
  LabelBand $s $x $cy $w 18 11
  $cy += 22
  $hf = FitFont (Plain $s.head) 19 14 'Bold' ($w - 18) 66 $HEADF
  $used = RichT $s.head $hf.Size $INK ($x + 7) $cy ($w - 14) 66 'Bold' 'Bold' $RED $HEADF
  $cy += [Math]::Max($used, 44) + 4
  $sceneH = ($y + $h) - $cy - 96
  Scene ($x + 7) $cy ($w - 14) $sceneH $s.scene $s.sky
  $cy += $sceneH + 5
  [void](RichT $s.detail 11 $INK ($x + 7) $cy ($w - 14) 30)
  $cy += 31
  $wf = F 10.5 'Regular'
  $wl = 'WHY IT MATTERS: '
  $ww = (MeasureT $wl (F 10.5 'Bold')).Width
  [void](T1 $wl (F 10.5 'Bold') $RED ($x + 7) $cy)
  $spw = (MeasureT 'a a' $wf).Width - (MeasureT 'aa' $wf).Width
  $pad = ' ' * [int][Math]::Ceiling($ww / $spw)
  [void](T ($pad + $s.why) (F 10.5 'Italic') $SUB ($x + 7) $cy ($w - 14) 30)
  Footer $s $x ($y + $h - 19) $w 9
}
function SmallPanel($s, [float]$x, [float]$y, [float]$w, [float]$h) {
  PanelFrame $x $y $w $h $s
  LabelBand $s $x $y $w 15 9
  $cy = $y + 18
  $hf = FitFont (Plain $s.head) 13.5 11 'Bold' ($w - 14) 46 $HEADF
  [void](RichT $s.head $hf.Size $INK ($x + 5) $cy ($w - 10) 46 'Bold' 'Bold' $RED $HEADF)
  $cy += 47
  $sceneH = ($y + $h) - $cy - 50
  Scene ($x + 5) $cy ($w - 10) $sceneH $s.scene $s.sky
  $cy += $sceneH + 3
  [void](RichT $s.detail 9.5 $INK ($x + 5) $cy ($w - 10) 27)
  Footer $s $x ($y + $h - 16) $w 8
}

$py = 174
$lw3 = (1024 - 24 - 12) / 3
for ($i = 0; $i -lt 3; $i++) { LeadPanel $Stories[$i] (12 + $i * ($lw3 + 6)) $py $lw3 286 }
$sw5 = (1024 - 24 - 24) / 5
$r1 = $py + 286 + 8; $sh = 164
for ($i = 0; $i -lt 5; $i++) { SmallPanel $Stories[3 + $i] (12 + $i * ($sw5 + 6)) $r1 $sw5 $sh }
$r2 = $r1 + $sh + 8
for ($i = 0; $i -lt 5; $i++) { SmallPanel $Stories[8 + $i] (12 + $i * ($sw5 + 6)) $r2 $sw5 $sh }

# ---- also on + map
$by = $r2 + $sh + 8
$bh = $H - $by - 8
Box 12 $by 1000 $bh $PAPER2
Frame 12 $by 1000 $bh 0.9
[void](T1 $AlsoTitle (F 12.5 'Regular' $COND) $RED 20 ($by + 3.5))
$colW = 328; $lineH = 13.6
for ($i = 0; $i -lt $Also.Count; $i++) {
  $a = $Also[$i]
  $col = [Math]::Floor($i / [Math]::Ceiling($Also.Count / 2))
  $row = $i % [Math]::Ceiling($Also.Count / 2)
  $ax = 20 + $col * ($colW + 12); $ay = $by + 22 + $row * $lineH
  $tagF = F 9.5 'Regular' $COND
  $tw = (MeasureT $a.tag $tagF).Width
  [void](T1 $a.tag $tagF $RED $ax ($ay + 0.3))
  $srcF = F 8 'Italic'
  $srw = (MeasureT $a.src $srcF).Width
  [void](T1 $a.src $srcF $SUB ($ax + $colW - $srw) ($ay + 1.2))
  $avail = $colW - $tw - $srw - 14
  $fs = 9.5
  while ($fs -gt 8.25 -and (RichW $a.text $fs) -gt $avail - 1) { $fs -= 0.25 }
  [void](RichT $a.text $fs $INK ($ax + $tw + 6) ($ay + 0.5 + (9.5 - $fs) / 2) $avail 13)
}
$mx = 700; $mw = 304; $mh = 118
[void](T1 $MapTitle (F 10 'Regular' $COND) $RED $mx ($by + 5) $mw)
Map $mx ($by + 19) $mw $mh $Pins

# ---- footer lines
$fy = $by + 22 + [Math]::Ceiling($Also.Count / 2) * $lineH + 4
if ($fy -lt $by + 19 + $mh + 4) { $fy = $by + 19 + $mh + 4 }
$xl = 'EXCLUDED ' + [char]0x2013 + ' NOT 5 DEC:  '
$xw = (MeasureT $xl (F 9.5 'Regular' $COND)).Width
[void](T1 $xl (F 9.5 'Regular' $COND) $RED 20 ($fy - 0.5))
$uh = T $Excluded (F 9 'Regular') $INK (20 + $xw) $fy (984 - $xw) 26
$fy += $uh + 3
# legend
$lx = 20
$lx += (T1 'STATUS:' (F 9.5 'Regular' $COND) $INK $lx $fy) + 6
foreach ($k in @('CONFIRMED', 'OFFICIAL', 'REPORTED', 'CLAIM')) {
  $cw2 = ChipW $k 8
  [void](Chip $k ($lx + $cw2) $fy 8)
  $lx += $cw2 + 4
  $lx += (T1 $Legend[$k] (F 8.5 'Regular') $INK $lx ($fy + 1)) + 12
}
[void](RichT (('->  cause and effect  ' + [char]0x00B7 + '  *red bold* = key fact  ' + [char]0x00B7 + '  red frame = top-4 story')) 8.5 $INK ($lx + 4) ($fy + 1) (1004 - $lx) 13)
$fy += 16
[void](T $Footnote (F 8.5 'Italic') $SUB 20 $fy 984 ($H - 8 - $fy))

# ---- printed-paper finish: fixed-seed grain and aged edges (deterministic)
$rng = New-Object System.Random 51226
$gd = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(18, 70, 50, 25))
$gl = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(26, 255, 250, 235))
for ($i = 0; $i -lt 16000; $i++) { $G.FillRectangle($gd, $rng.Next(0, $W), $rng.Next(0, $H), 1, 1) }
for ($i = 0; $i -lt 12000; $i++) { $G.FillRectangle($gl, $rng.Next(0, $W), $rng.Next(0, $H), 1, 1) }
$gd.Dispose(); $gl.Dispose()
$vp = New-Object System.Drawing.Drawing2D.GraphicsPath
$vp.AddEllipse(-250, -250, ($W + 500), ($H + 500))
$pgb = New-Object System.Drawing.Drawing2D.PathGradientBrush($vp)
$pgb.CenterColor = [System.Drawing.Color]::FromArgb(0, 120, 90, 40)
$pgb.SurroundColors = [System.Drawing.Color[]]@([System.Drawing.Color]::FromArgb(80, 110, 78, 30))
$pgb.FocusScales = [System.Drawing.PointF]::new(0.55, 0.55)
$G.FillRectangle($pgb, 0, 0, $W, $H)
$pgb.Dispose(); $vp.Dispose()

# ---- save
$G.Dispose()
$bmp.Save((Join-Path (Get-Location) $Out), [System.Drawing.Imaging.ImageFormat]::Png)
if ($Preview) {
  $pw = 300
  $sm = New-Object System.Drawing.Bitmap($pw, $pw)
  $g2 = [System.Drawing.Graphics]::FromImage($sm)
  $g2.InterpolationMode = 'HighQualityBicubic'
  $g2.DrawImage($bmp, 0, 0, $pw, $pw)
  $g2.Dispose()
  $sm.Save((Join-Path (Get-Location) $Preview), [System.Drawing.Imaging.ImageFormat]::Png)
  $sm.Dispose()
}
$bmp.Dispose()
if ($script:Warn.Count) { $script:Warn | ForEach-Object { Write-Output "WARN $_" } } else { Write-Output 'OK no layout warnings' }
