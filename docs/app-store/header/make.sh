#!/bin/zsh
# Makes the App Store's header and search pictures and header film, Google Play's film and banner, and the tall film. Needs Chrome, ImageMagick, uv and ffmpeg. Name one to make only that one: header, search, film, play, tall, banner.
set -e
cd ${0:a:h}; mkdir -p out
shoot() { "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --disable-gpu --hide-scrollbars --user-data-dir=$PWD/out/profile-$3 --allow-file-access-from-files --enable-logging=stderr --window-size=$2 --virtual-time-budget=120000 --screenshot=$PWD/out/$3.png "file://$PWD/$1" 2>&1 | grep -E 'Uncaught|SyntaxError' || true }
typeset -A art=(header 2560,1098 search 2560,1707 play 2560,1440 tall 1440,2560 banner 2560,1250) page=(header 3840,1646 search 3840,2560 banner 2560,1250) words=(header 3840,6584 play 2560,5760 tall 1440,10240)
engine() {
  w=${art[$1]%,*}; h=${art[$1]#*,}
  sed "s/const W = 1000,/const W = $w,/; s/H = 1500;/H = $h;/; s/i < 520/i < $((w * h / 2900))/; s/vg = 1 - 0.055 \* Math.pow(.*, 3);/vg = 1;/; s/return { W, H, Painting,/return { paper, W, H, Painting,/" ../../superpowers/reference/emaki/engine.js > out/engine-$1.js
}
film() {
  engine $1; shoot "film-words.html#$1" $words[$1] words-$1; python3 plates.py $1
  run() { uv run -q --no-project --python 3.13 --with numpy --with opencv-python-headless python $@ }
  [[ $1 == header ]] || run sound.py $1
  run film.py $1
}
for n in ${@:-header search film play tall banner}; do
  case $n in
    film) film header; continue;;
    play|tall) film $n; continue;;
  esac
  engine $n; paint=paint-header.html#$n; [[ $n == search ]] && paint=paint-search.html
  shoot $paint $art[$n] $n-art
  shoot $n.html $page[$n] $n-page
  if [[ $n == banner ]]; then magick out/banner-page.png -filter Lanczos -resize 1024x500! -alpha off -depth 8 PNG24:out/Pilgrim-banner-1024x500.png
  else magick out/$n-page.png -alpha off -depth 8 PNG24:out/Pilgrim-$n-${page[$n]/,/x}.png; fi
done
