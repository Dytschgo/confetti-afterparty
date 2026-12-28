# Approved interface artwork

[Afterglow-SP.html](Afterglow-SP.html) is the approved reference for the skill tree. Open it locally to see the design. For current prices, rewards and controls, use the [campaign progression guide](../progression-economy.md#skill-points). The earlier five interface options and the three-branch skill prototype are archived in the local history at `0d89d15a`.

## Afterglow

The HTML contains the original 1672 × 941 concept sheet and three skill pictures drawn in SVG. To rebuild the textures, run these steps from the repository root with Python, NumPy and Pillow. The [extractor](../../ui/art/tools/extract_afterglow.py) writes directly to [ui/art](../../ui/art).

1. Decode the PNG in the HTML's CSS into a temporary folder. In PowerShell, run

   ```powershell
   $work = New-Item -ItemType Directory -Path (Join-Path $env:TEMP ([guid]::NewGuid()))
   $html = Get-Content -Raw -LiteralPath 'docs/interaction-options/Afterglow-SP.html'
   $png = [regex]::Match($html, 'data:image/png;base64,([A-Za-z0-9+/=]+)').Groups[1].Value
   [IO.File]::WriteAllBytes("$work/01-afterglow.png", [Convert]::FromBase64String($png))
   python -I ui/art/tools/extract_afterglow.py "$work/01-afterglow.png"
   ```

   This recreates nine skill pictures, three backdrops and three confetti textures. The sheet's SHA-256 is `777209378d1e6daca8d4f7b80710ee7293b46bc708591cbe6291a80c59f67931`.

2. To rebuild the other three skill pictures, render the SVG symbols `nova-art`, `disco-art` and `time-art` with their gradient definitions. Save them as `supernova.png`, `disco_ball.png` and `time_warp.png` in a separate folder. Pass that folder as the extractor's second argument. It processes every PNG there.

[UI art provenance](../../ui/art/PROVENANCE.md) covers the remaining artwork, [control drawings](../../ui/art/tools/draw_controls.py) and [metallic UI crops](../../ui/art/tools/extract_ui_art.py).

## Title screen

[The original title painting](title_party_a.png) supplies the [backdrop](../../ui/art/title_party.jpg) used by [the title screen](../../ui/ui_art.gd). Save it at its original size with Pillow's JPEG quality set to 93.

```python
from PIL import Image

Image.open("docs/interaction-options/title_party_a.png").save("ui/art/title_party.jpg", quality=93)
```
