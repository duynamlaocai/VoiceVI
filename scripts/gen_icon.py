from PIL import Image, ImageDraw

size = 256
img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
draw = ImageDraw.Draw(img)

# Dark squircle + blue circle
draw.rounded_rectangle((0, 0, size - 1, size - 1), radius=56, fill=(20, 22, 28, 255))
draw.ellipse((24, 24, size - 24, size - 24), fill=(10, 124, 255, 255))

cx, cy = size // 2, size // 2
# White mic capsule
draw.rounded_rectangle((cx - 16, cy - 42, cx + 16, cy + 10), radius=16, fill=(255, 255, 255, 255))
# Cradle arc + stem + base
draw.arc((cx - 28, cy - 20, cx + 28, cy + 28), start=10, end=170, fill=(255, 255, 255, 255), width=7)
draw.line((cx, cy + 28, cx, cy + 48), fill=(255, 255, 255, 255), width=7)
draw.line((cx - 20, cy + 48, cx + 20, cy + 48), fill=(255, 255, 255, 255), width=7)

# Soundwave bars + outer dots matching reference
mid_y = cy - 12
for dx, h in [(38, 26), (52, 46), (66, 56), (80, 34)]:
    for s in (-1, 1):
        x = cx + s * dx
        draw.rounded_rectangle((x - 4, mid_y - h // 2, x + 4, mid_y + h // 2), radius=4, fill=(255, 255, 255, 255))

for dx in (94, 105):
    for s in (-1, 1):
        x = cx + s * dx
        draw.ellipse((x - 4, mid_y - 4, x + 4, mid_y + 4), fill=(255, 255, 255, 255))

img.save("icon.png")
img.save("CydiaIcon.png")
print("Generated icon.png and CydiaIcon.png")
