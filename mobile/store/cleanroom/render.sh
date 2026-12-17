#!/usr/bin/env bash
# Run with librsvg installed. All Android sizes share the same mark.
set -eu
cd "$(dirname "$0")"
res=../../android/app/src/main/res
mark='<path fill="#87f1d3" d="M391 161A166 166 0 1 0 121 345L99 423Q96 438 111 432L194 397A166 166 0 0 0 391 325Q402 305 380 297L348 285Q333 280 323 295A102 102 0 1 1 323 191Q333 206 348 201L380 189Q402 181 391 161Z"/>
<path stroke="#ff8978" stroke-width="31" stroke-linecap="round" d="M207 229V257M263 182V304M319 222V264M375 238V248"/>'
bg='<rect width="512" height="512" fill="#102438"/>'
svg() {
  printf '<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">%s</svg>\n' "$1"
}
svg "$bg$mark" > icon.svg
rsvg-convert icon.svg -o icon.png
cp icon.png ../../assets/images/pinepods-logo.png
svg "<circle cx='256' cy='256' r='256' fill='#102438'/>$mark" | rsvg-convert -o ../../assets/images/favicon.png
cp ../../assets/images/favicon.png "$res/drawable/pinepods_splash_logo.png"
for spec in mdpi:48 hdpi:72 xhdpi:96 xxhdpi:144 xxxhdpi:192; do
  folder="$res/mipmap-${spec%:*}"
  size=${spec#*:}
  rsvg-convert -w "$size" icon.svg -o "$folder/ic_launcher.png"
  svg "<circle cx='256' cy='256' r='256' fill='#102438'/>$mark" | rsvg-convert -w "$size" -o "$folder/ic_launcher_round.png"
  layer="<g transform='translate(50 50) scale(.805)'>$mark</g>"
  svg "$layer" | rsvg-convert -w "$((size*9/4))" -o "$folder/ic_launcher_foreground.png"
  svg "$layer" | sed -E 's/#[a-f0-9]{6}/#ffffff/g' | rsvg-convert -w "$((size*9/4))" -o "$folder/ic_launcher_monochrome_foreground.png"
done
{
  echo '<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="500" viewBox="0 0 1024 500"><rect width="1024" height="500" fill="#102438"/>'
  for i in {0..13}; do
    echo "<circle cx='775' cy='250' r='$((146+17*i))' fill='none' stroke='#87f1d3' stroke-width='2' opacity='0.$((36-i*2))'/>"
  done
  echo "<g transform='translate(582 60) scale(.75)'>$mark</g>"
  echo '<g font-family="Liberation Sans"><text x="74" y="238" font-weight="bold" font-size="86" letter-spacing="-3" fill="#fff7ed">Cleanroom</text><text x="78" y="298" font-size="31" fill="#87f1d3">A podcast club in your pocket.</text></g></svg>'
} > feature.svg
rsvg-convert feature.svg -o feature.png
