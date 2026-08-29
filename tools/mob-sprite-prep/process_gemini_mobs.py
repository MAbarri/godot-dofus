#!/usr/bin/env python3
from __future__ import annotations

import glob
import os
import re
import sys

import numpy as np
from PIL import Image

MOB_DIR = os.path.join(
	os.path.dirname(__file__),
	"..",
	"..",
	"assets",
	"textures",
	"actor",
	"mob",
)
MOB_DIR = os.path.normpath(MOB_DIR)

NAMES = [
	"Bonely",
	"Skelington",
	"Rattleman",
	"Femur Ferguson",
	"The Unfinished",
	"Pocketus Maximus",
	"Sir Robbin'",
	"The Tax Collector",
	"Two-Blade Trevor",
	"Greg the Professional",
	"Rage Rooster",
	"Battle Cow",
	"The Sheepish Assassin",
	"Murderous Goose",
	"War Pig",
	"Rocky Balboa",
	"Pebble",
	"Boulder Dash",
	"Granite Gobbler",
	"The Rock Bottom",
	"Flexfin",
	"Bass Armstrong",
	"Tuna Turner",
	"Squat Salmon",
	"The Codfather",
	"Stump Fury",
	"Branch Manager",
	"Logan",
	"Timber Rage",
	"The Lumber Grudge",
	"Bob the Builder's Cousin",
	"Hard Hat Harry",
	"Foreman Baldric",
	"Concrete Carl",
	"The Union Boss",
]

CELL = 128
OUT_W = 128
OUT_H = 256
PAD = 6
WHITE_THRESH = 242
ALPHA_CUTOFF = 12


def birth_time(path: str) -> float:
	st = os.stat(path)
	return float(getattr(st, "st_birthtime", st.st_mtime))


def slugify(name: str) -> str:
	text = name.strip().lower()
	text = text.replace("'", "")
	text = re.sub(r"[^a-z0-9]+", "_", text)
	return text.strip("_")


def remove_white_background(img: Image.Image) -> Image.Image:
	arr = np.array(img.convert("RGBA"), dtype=np.uint8)
	rgb = arr[:, :, :3].astype(np.int16)
	mask = (
		(rgb[:, :, 0] >= WHITE_THRESH)
		& (rgb[:, :, 1] >= WHITE_THRESH)
		& (rgb[:, :, 2] >= WHITE_THRESH)
	)
	arr[mask, 3] = 0
	near = (
		(rgb[:, :, 0] >= WHITE_THRESH - 8)
		& (rgb[:, :, 1] >= WHITE_THRESH - 8)
		& (rgb[:, :, 2] >= WHITE_THRESH - 8)
		& (~mask)
	)
	if near.any():
		dist = np.max(255 - rgb, axis=2).astype(np.float32)
		fade = np.clip((dist - 4.0) / 12.0, 0.0, 1.0)
		alpha = arr[:, :, 3].astype(np.float32)
		alpha[near] = alpha[near] * fade[near]
		arr[:, :, 3] = np.clip(alpha, 0, 255).astype(np.uint8)
	return Image.fromarray(arr)


def opaque_bbox(img: Image.Image) -> tuple[int, int, int, int] | None:
	arr = np.array(img)
	ys, xs = np.where(arr[:, :, 3] > ALPHA_CUTOFF)
	if xs.size == 0:
		return None
	return int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1


def fit_into_cell(img: Image.Image) -> Image.Image:
	cell = Image.new("RGBA", (CELL, CELL), (0, 0, 0, 0))
	bbox = opaque_bbox(img)
	if bbox is None:
		return cell
	cropped = img.crop(bbox)
	cw, ch = cropped.size
	max_w = CELL - PAD * 2
	max_h = CELL - PAD * 2
	scale = min(max_w / float(cw), max_h / float(ch))
	nw = max(1, int(round(cw * scale)))
	nh = max(1, int(round(ch * scale)))
	resized = cropped.resize((nw, nh), Image.Resampling.LANCZOS)
	x = (CELL - nw) // 2
	y = CELL - PAD - nh
	cell.paste(resized, (x, y), resized)
	return cell


def process_sheet(path: str) -> Image.Image:
	src = Image.open(path).convert("RGBA")
	clean = remove_white_background(src)
	w, h = clean.size
	mid = h // 2
	top = fit_into_cell(clean.crop((0, 0, w, mid)))
	bot = fit_into_cell(clean.crop((0, mid, w, h)))
	out = Image.new("RGBA", (OUT_W, OUT_H), (0, 0, 0, 0))
	out.paste(top, (0, 0), top)
	out.paste(bot, (0, CELL), bot)
	return out


def main() -> int:
	pattern = os.path.join(MOB_DIR, "Gemini_Generated_Image*.jpeg")
	files = sorted(glob.glob(pattern), key=birth_time)
	if not files:
		print(f"No Gemini images found in {MOB_DIR}", file=sys.stderr)
		return 1
	names = NAMES[: len(files)]
	print(f"Processing {len(files)} images -> {len(names)} names")
	if len(NAMES) > len(files):
		skipped = NAMES[len(files) :]
		print("Skipped names (no source image):", ", ".join(skipped))
	written: list[str] = []
	for src, name in zip(files, names):
		slug = slugify(name)
		out_path = os.path.join(MOB_DIR, f"chr_pawn_{slug}.png")
		sheet = process_sheet(src)
		sheet.save(out_path, "PNG")
		written.append(out_path)
		print(f"OK  {os.path.basename(src)} -> {os.path.basename(out_path)}")
	for src in files:
		os.remove(src)
		print(f"RM  {os.path.basename(src)}")
	print(f"Done. Wrote {len(written)} sprites.")
	return 0


if __name__ == "__main__":
	raise SystemExit(main())
