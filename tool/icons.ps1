# Draw the AirAPK mark at native scale for both desktop runners.
Add-Type -AssemblyName System.Drawing
$base = Join-Path $PSScriptRoot '..'
$icons = @()
foreach($n in @(16,24,32,48,64,128,256,512,1024)){
  $bitmap = [System.Drawing.Bitmap]::new($n,$n)
  $g = [System.Drawing.Graphics]::FromImage($bitmap)
  $g.SmoothingMode = 'AntiAlias'
  $g.ScaleTransform($n/100.0,$n/100.0)
  $path = [System.Drawing.Drawing2D.GraphicsPath]::new()
  $path.AddArc(3,3,46,46,180,90)
  $path.AddArc(51,3,46,46,270,90)
  $path.AddArc(51,51,46,46,0,90)
  $path.AddArc(3,51,46,46,90,90)
  $path.CloseFigure()
  $brush = [System.Drawing.Drawing2D.LinearGradientBrush]::new([System.Drawing.Rectangle]::new(0,0,100,100),[System.Drawing.Color]::FromArgb(10,171,148),[System.Drawing.Color]::FromArgb(0,110,105),45.0)
  $g.FillPath($brush,$path)
  $pen = [System.Drawing.Pen]::new([System.Drawing.Color]::White,6)
  $pen.StartCap = $pen.EndCap = 'Round'
  $g.DrawArc($pen,19,18,62,62,126,288)
  $g.DrawArc($pen,32,31,36,36,129,282)
  $g.FillEllipse([System.Drawing.Brushes]::White,43,42,14,14)
  $stream = [System.IO.MemoryStream]::new()
  $bitmap.Save($stream,[System.Drawing.Imaging.ImageFormat]::Png)
  if($n -le 256){$icons+=@(@{size=$n;png=$stream.ToArray()})}
  if($n -notin @(24,48)){
    [System.IO.File]::WriteAllBytes((Join-Path $base "macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_$n.png"),$stream.ToArray())
  }
  $stream.Dispose(); $brush.Dispose(); $pen.Dispose(); $path.Dispose(); $g.Dispose(); $bitmap.Dispose()
}
$writer=[System.IO.BinaryWriter]::new([System.IO.File]::Create((Join-Path $base 'windows/runner/resources/app_icon.ico')))
$writer.Write([uint16]0); $writer.Write([uint16]1); $writer.Write([uint16]$icons.Count)
$pos=6+16*$icons.Count
foreach($icon in $icons){
  $writer.Write([byte]($icon.size%256)); $writer.Write([byte]($icon.size%256))
  $writer.Write([uint16]0); $writer.Write([uint16]1); $writer.Write([uint16]32)
  $writer.Write([int]$icon.png.Length); $writer.Write([int]$pos)
  $pos+=$icon.png.Length
}
foreach($icon in $icons){ $writer.Write([byte[]]$icon.png) }
$writer.Dispose()
