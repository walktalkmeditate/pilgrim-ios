# Cuts recordings of the Android app into play-phone.mp4, what the phone in the Google Play film shows.
#   phone.py folder     the folder holds the takes named below, filmed from an emulator with made-up walks
import subprocess, sys
FADE = 0.35
TRUE = "format=gbrp,lutrgb=r='val+2':g='val+1':b='val+3',"   # the emulator records a little yellower than the screen is
CUT = [  # take, from second, how many times faster, on screen until
    ("home.mp4", 1.0, 1.0, 2.6), ("steps/%03d.png", 0, 1, 8.5), ("talk.mp4", 8.3, 1.7, 11.1), ("words.png", 0, 1, 14.5),
    ("sit.mp4", 2.6, 1.25, 20.2), ("summary.png", 0, 1, 22.5), ("inking.mp4", 1.95, 1.0, 26.9), ("painting.png", 0, 1, 30.0)]
args, chain, at = [], [], 0.0
for i, (take, start, speed, until) in enumerate(CUT):
    long = until - at + (FADE if i else 0); path = f"{sys.argv[1]}/{take}"
    if "%" in take: args += ["-framerate", "30", "-i", path]
    else: args += ["-loop", "1", "-t", str(long + 1), "-i", path] if take.endswith("png") else ["-ss", str(start), "-t", str(long * speed + 0.5), "-i", path]
    chain.append(f"[{i}:v]setpts=(PTS-STARTPTS)/{speed},fps=30,tpad=stop_mode=clone:stop_duration=6,trim=duration={long:.3f},setpts=PTS-STARTPTS,{'' if take.endswith('png') else TRUE}scale=660:1472:flags=lanczos:out_color_matrix=bt709:out_range=tv,setsar=1,format=yuv444p,settb=1/30[v{i}]"); at = until
last = "v0"
for i in range(1, len(CUT)):
    chain.append(f"[{last}][v{i}]xfade=transition=fade:duration={FADE}:offset={CUT[i - 1][3] - FADE:.3f}[x{i}]"); last = f"x{i}"
subprocess.run(["ffmpeg", "-y", "-v", "error", *args, "-filter_complex", ";".join(chain), "-map", f"[{last}]", "-c:v", "libx264", "-crf", "14", "-preset", "slow", "-pix_fmt", "yuv444p", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-an", "play-phone.mp4"], stdin=subprocess.DEVNULL, check=True)
