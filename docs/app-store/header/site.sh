#!/bin/zsh
# Makes pilgrimapp.org's copies of the two films with the app in them: site.sh path/to/pilgrim-landing/assets/film. Run make.sh play tall first.
set -e
to=${1:A}; cd ${0:a:h}; [[ -d $to ]] || { echo "No folder $to" >&2; exit 1 }
for n in wide,play-2560x1440,1920:1080,1600x tall,tall-1440x2560,1080:1920,1080x; do
  p=(${(s:,:)n})
  ffmpeg -v error -y -i out/Pilgrim-$p[2].mp4 -vf "scale=${p[3]}:flags=lanczos" -c:v libx264 -preset slow -crf 24 -profile:v high -pix_fmt yuv420p -colorspace bt709 -color_primaries bt709 -color_trc bt709 -c:a aac -b:a 128k -movflags +faststart $to/walk-$p[1].mp4 </dev/null
  ffmpeg -v error -y -i out/Pilgrim-$p[2].mp4 -frames:v 1 out/first.png </dev/null; magick out/first.png -resize $p[4] -quality 62 $to/first-$p[1].webp
done
uv run -q --no-project --python 3.13 --with numpy --with opencv-python-headless python walker.py; magick out/walker.png -define webp:lossless=true $to/walker.webp
