# Cuts the walker out of the ink, as they stand in the wide film's first frame, for the page they step out of. 150 x 180, with their feet 165 down.
import sys; sys.argv = ["film.py", "play"]
import numpy as np, cv2, film
step = int(film.walker(0.0)[1] * 20) % 20; w, h, foot, tall = 2 * film.WX, film.WU + film.WD, film.WU, film.TALL
a = np.fromfile(f"out/plates-play/walk{step}.f32", np.float32).reshape(h, w, 6); T, C = np.clip(a[..., :3], 0, 1), np.clip(a[..., 3:], 0, None)
alpha = 1 - T.min(-1); solid = np.maximum(alpha, 0.05)[..., None]
# a stroke lets some of the paper's color through; what it lets through is given back as its own tint
color = np.clip(np.where(alpha[..., None] > 0.004, C / np.maximum(alpha, 0.004)[..., None], 0) + (T - T.min(-1, keepdims=True)) * 0.95 / solid, 0, 1)
x, y = w // 2 - tall // 2, foot - round(tall * 1.1); cut = np.dstack([color[..., ::-1], alpha])[y:y + round(tall * 1.2), x:x + tall]
cv2.imwrite("out/walker.png", (np.clip(cut, 0, 1) * 255).round().astype(np.uint8))
