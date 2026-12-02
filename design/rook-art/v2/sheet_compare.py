# Lays 4 renders out like the sheet (mirrored back to the sheet's facing), on its grey, under the sheet; prints colour stats.
import cv2, numpy as np, sys
pre, sheetp, outp = sys.argv[1], sys.argv[2], sys.argv[3]
sheet = cv2.imread(sheetp); H, W = sheet.shape[:2]
canvas = np.full_like(sheet, 149)
xs = [180, 470, 840, 1200]
for k in range(4):
    im = cv2.imread(f"{pre}_{k}.png", cv2.IMREAD_UNCHANGED); im = cv2.flip(im, 1)
    s = 500/700; im = cv2.resize(im, (int(700*s), int(700*s)), interpolation=cv2.INTER_AREA)
    a = im[:,:,3:]/255.0; x0 = xs[k]-im.shape[1]//2; y0 = 650-im.shape[0]+ 20
    x0c, x1c = max(0,x0), min(W, x0+im.shape[1]); reg = canvas[y0:y0+im.shape[0], x0c:x1c]
    sub = im[:, x0c-x0:x1c-x0]; aa = sub[:,:,3:]/255.0
    canvas[y0:y0+im.shape[0], x0c:x1c] = (sub[:,:,:3]*aa + reg*(1-aa)).astype(np.uint8)
def stats(img, name):
    m = np.abs(img.astype(int)-149).sum(2) > 45; px = img[m][:, ::-1]
    print(name, "RGB p10", np.percentile(px,10,0).astype(int), "p50", np.percentile(px,50,0).astype(int), "p90", np.percentile(px,90,0).astype(int))
stats(sheet, "sheet"); stats(canvas, "ours ")
cv2.imwrite(outp, np.vstack([sheet, canvas]))
