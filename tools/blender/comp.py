import numpy as np, json, os, sys
from PIL import Image, ImageFilter
b = np.asarray(Image.open(sys.argv[1]).convert('RGB')).astype(np.float32) / 255
dimg = Image.open(sys.argv[2]); W, H = dimg.size
d = np.asarray(dimg).astype(np.float32)
mx = 65535 if d.max() > 255 else 255
dist = d[..., 0] / mx * 600; hgt = d[..., 1] / mx * 50 - 5; alpha = d[..., 3] / mx
sun = json.load(open(os.path.join(os.path.dirname(os.path.abspath(sys.argv[1])), 'anchors.json')))['sun']; sx, sy = sun[0] * W / 1600, sun[1] * H / 900
yy, xx = np.mgrid[0:H, 0:W]
rr = np.sqrt((xx - sx) ** 2 + (yy - sy) ** 2) / W
haze_col = np.array([0.89, 0.63, 0.50])
sun_col = np.array([1.0, 0.86, 0.72])
glow = np.exp(-rr / 0.12)[..., None]
hc = haze_col * (1 - glow * 0.6) + sun_col * glow * 0.6
f_d = (1 - np.exp(-dist / 300)) * 0.6
f_g = (1 - np.exp(-dist / 140)) * np.exp(-np.clip(hgt + 1.5, 0, None) / 4.0) * 0.5
f = 1 - (1 - f_d) * (1 - f_g)
f = f * alpha + 0.0 * (1 - alpha)
out = b * (1 - f[..., None]) + hc * f[..., None]
# light shafts: radial blur of the bright sky toward the sun
sky = (1 - alpha)[..., None] * np.clip(out - 0.7, 0, 1) * 1.8
src = Image.fromarray((np.clip(sky, 0, 1) * 255).astype(np.uint8))
acc = np.zeros_like(out)
n = 40
for i in range(n):
    s = 1 + i * 0.012
    a = 1 / s; c = sx - a * sx; e = sy - a * sy
    im = src.transform((W, H), Image.AFFINE, (a, 0, c, 0, a, e), resample=Image.BILINEAR)
    acc += np.asarray(im).astype(np.float32) / 255 * (1 - i / n)
acc /= n * 0.5
out = out + acc * np.array([1.0, 0.8, 0.62]) * 0.32 * alpha[..., None] + acc * 0.06
# backlit dust motes
rg = np.random.default_rng(5)
mot = Image.new('L', (W, H), 0)
from PIL import ImageDraw
dr = ImageDraw.Draw(mot)
for k in range(240):
    x = rg.uniform(0, W); y = rg.uniform(H * 0.15, H); rad = rg.uniform(0.5, 1.7) * W / 1600
    dr.ellipse((x - rad, y - rad, x + rad, y + rad), fill=int(rg.uniform(60, 200)))
mot = np.asarray(mot.filter(ImageFilter.GaussianBlur(1.1 * W / 1600))).astype(np.float32) / 255
near_sun = np.exp(-rr / 0.35)
out = out + (mot * (0.04 + 0.4 * near_sun))[..., None] * np.array([1.0, 0.85, 0.7])
# bloom
lum = out.mean(2, keepdims=True)
br = np.clip(out - 0.86, 0, 1) * 1.4 + np.clip(b - 0.9, 0, 1) * 0.0
bimg = Image.fromarray((np.clip(br, 0, 1) * 255).astype(np.uint8))
bl = sum(np.asarray(bimg.filter(ImageFilter.GaussianBlur(r * W / 1600))).astype(np.float32) / 255 * w for r, w in ((5, 0.45), (20, 0.35), (60, 0.25)))
out = out + bl
# grade: lift shadows warm, vignette, grain
out = np.clip(out, 0, 1.2) * 0.95 + np.array([0.02, 0.01, 0.015])
vig = 1 - 0.22 * (((xx / W - 0.5) * 1.3) ** 2 + ((yy / H - 0.5) * 1.6) ** 2)
out = out * vig[..., None]
out += np.random.default_rng(1).normal(0, 0.008, out.shape)
Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8)).save(sys.argv[3])
print('saved', sys.argv[3])
