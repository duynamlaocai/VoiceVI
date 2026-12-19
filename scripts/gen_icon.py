from PIL import Image, ImageDraw

size = 256
img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
draw = ImageDraw.Draw(img)

# Dark squircle background
draw.rounded_rectangle((0, 0, size - 1, size - 1), radius=56, fill=(20, 22, 28, 255))
# Blue circular badge
draw.ellipse((32, 32, size - 32, size - 32), fill=(10, 124, 255, 255))

# White microphone capsule
cx, cy = size // 2, size // 2 - 8
draw.rounded_rectangle((cx - 18, cy - 42, cx + 18, cy + 14), radius=18, fill=(255, 255, 255, 255))
# Cradle arc
draw.arc((cx - 32, cy - 18, cx + 32, cy + 32), start=10, end=170, fill=(255, 255, 255, 255), width=8)
# Stem & base
draw.line((cx, cy + 32, cx, cy + 54), fill=(255, 255, 255, 255), width=8)
draw.line((cx - 22, cy + 54, cx + 22, cy + 54), fill=(255, 255, 255, 255), width=8)

# Soundwave bars
for dx, h in [(46, 36), (62, 22)]:
    for sign in (-1, 1):
        x = cx + sign * dx
        draw.rounded_rectangle((x - 4, cy - 14 - h // 2, x + 4, cy - 14 + h // 2), radius=4, fill=(255, 255, 255, 255))

img.save("icon.png")
img.save("CydiaIcon.png")
print("Generated icon.png and CydiaIcon.png")
