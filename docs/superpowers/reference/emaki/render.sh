#!/bin/zsh
# Paints every case, or only the ones named, in headless Chrome, six browsers at a time, and keeps a 100 x 150 copy of each.
cd ${0:a:h}; mkdir -p out; names=($@); (( $#names )) || names=($(node -p 'JSON.parse(require("fs").readFileSync("../../../../UnitTests/Fixtures/Emaki/fixtures.json")).cases.map(c=>c.name).join(" ")'))
one() { local g=(${=1}) k=$2; "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --disable-gpu --hide-scrollbars --user-data-dir=$PWD/out/prof-$k --allow-file-access-from-files --enable-logging=stderr --window-size=$((1000*$#g)),1500 --virtual-time-budget=60000 --screenshot=$PWD/out/g$k.png "file://$PWD/case.html#${(j:,:)g}" 2>&1 | grep FAILED
  local i=0; for n in $g; do magick out/g$k.png -crop 1000x1500+$((1000*i))+0 +repage out/$n.png; magick out/$n.png -filter box -resize 100x150 -strip ../../../../UnitTests/Fixtures/Emaki/reference/$n.png; i=$((i+1)); done }
k=0; while (( $#names )); do one "${names[1,6]}" $k & k=$((k+1)); names=(${names[7,-1]}); (( k % 6 == 0 )) && wait; done; wait
