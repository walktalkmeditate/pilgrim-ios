#!/bin/zsh
# Makes the App Store's header and search pictures, and the header film. Needs Chrome, ImageMagick, uv and ffmpeg. Name one to make only that one: header, search, film.
set -e
cd ${0:a:h}; mkdir -p out
shoot() { "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --disable-gpu --hide-scrollbars --user-data-dir=$PWD/out/profile-$3 --allow-file-access-from-files --enable-logging=stderr --window-size=$2 --virtual-time-budget=120000 --screenshot=$PWD/out/$3.png "file://$PWD/$1.html" 2>&1 | grep -E 'Uncaught|SyntaxError' || true }
typeset -A art=(header 2560,1098 search 2560,1707) page=(header 3840,1646 search 3840,2560)
for n in ${@:-header search film}; do
  if [[ $n == film ]]; then
    [[ -f out/engine-header.js ]] || ./make.sh header
    shoot film-words 3840,6584 words; python3 plates.py
    uv run -q --no-project --python 3.13 --with numpy --with opencv-python-headless python film.py; continue
  fi
  w=${art[$n]%,*}; h=${art[$n]#*,}
  sed "s/const W = 1000,/const W = $w,/; s/H = 1500;/H = $h;/; s/i < 520/i < $((w * h / 2900))/; s/vg = 1 - 0.055 \* Math.pow(.*, 3);/vg = 1;/; s/return { W, H, Painting,/return { paper, W, H, Painting,/" ../../superpowers/reference/emaki/engine.js > out/engine-$n.js
  shoot paint-$n $art[$n] $n-art
  shoot $n $page[$n] $n-page
  magick out/$n-page.png -alpha off -depth 8 PNG24:out/Pilgrim-$n-${page[$n]/,/x}.png
done
