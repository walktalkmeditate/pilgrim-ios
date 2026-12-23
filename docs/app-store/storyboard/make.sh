#!/bin/zsh
# Paints the landscape, sets the phones and words on it, and cuts it into the App Store's three sizes. Needs Chrome and ImageMagick.
set -e
cd ${0:a:h}; mkdir -p out
# Emaki's own brush, on a sheet eight pages wide. The edge shading goes, because it would show at every join.
sed 's/const W = 1000,/const W = 8000,/; s/H = 1500;/H = 2173;/; s/i < 520/i < 6000/; s/vg = 1 - 0.055 \* Math.pow(.*, 3);/vg = 1;/' ../../superpowers/reference/emaki/engine.js > out/engine.js
shoot() { "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --disable-gpu --hide-scrollbars --user-data-dir=$PWD/out/profile --allow-file-access-from-files --window-size=$2 --virtual-time-budget=120000 --screenshot=$PWD/out/$3.png "file://$PWD/$1.html" 2>/dev/null }
shoot paint 8000,2173 scroll
shoot board 10560,2868 board
names=(quiet-walk path-appears say-it sit-still where-youve-been seal painting stays-with-you)
for size in 6.9:1320x2868 6.5:1284x2778 6.3:1206x2622; do mkdir -p out/size-${size%:*}-inch; done
for i in {1..8}; do
  name=$i-$names[i]
  magick out/board.png -crop 1320x2868+$((1320 * (i - 1)))+0 +repage -alpha off out/size-6.9-inch/$name.png
  for size in 6.5:1284x2778 6.3:1206x2622; do
    magick out/size-6.9-inch/$name.png -resize ${size#*:}^ -gravity center -extent ${size#*:} -alpha off out/size-${size%:*}-inch/$name.png
  done
  magick out/size-6.9-inch/$name.png -quality 90 $name.jpg
done
