#!/usr/bin/env python3
import json
import os
import struct
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ITEMS = os.path.join(ROOT, "data/models/world/items")
ICON_DIR = os.path.join(ROOT, "assets/textures/ui/icons/items")
SCRIPT_UID = "uid://btfykqdu2u351"
SCRIPT_PATH = "res://data/models/world/items/item_res.gd"

SLOTS = [
    (0, "Blade", "weapon"),
    (1, "Helm", "helmet"),
    (2, "Cuirass", "chestplate"),
    (3, "Left Band", "bracelet_left"),
    (4, "Right Band", "bracelet_right"),
    (5, "Greaves", "pants"),
    (6, "Boots", "boots"),
]

REGION_COLORS = {
    "starter": (140, 140, 145),
    "skeleton": (210, 205, 180),
    "thief": (90, 90, 120),
    "animal": (170, 110, 70),
    "rock": (120, 115, 105),
    "fish": (50, 110, 170),
    "tree": (70, 130, 70),
    "craftsman": (180, 90, 50),
    "quest": (200, 170, 70),
}

SETS = [
    {"id": "bone_watch", "name": "Bone Watch", "region": "skeleton", "rare": False, "min_level": 1, "role": "shielder", "resist": "resist_physical",
     "primary": "vitality", "weapon": "strength", "bonus": {"vitality": 8, "resist_physical": 10, "max_health": 15}},
    {"id": "unfinished_crown", "name": "Unfinished Crown", "region": "skeleton", "rare": True, "min_level": 8, "role": "generic", "resist": "resist_physical",
     "primary": "strength", "weapon": "strength", "bonus": {"strength": 12, "resist_physical": 16, "power": 6, "max_health": 24}},
    {"id": "cutpurse", "name": "Cutpurse", "region": "thief", "rare": False, "min_level": 10, "role": "ranged", "resist": "resist_air",
     "primary": "agility", "weapon": "agility", "bonus": {"agility": 6, "cast_range": 1, "resist_air": 10, "crit_rate": 6}},
    {"id": "imperial_tithe", "name": "Imperial Tithe", "region": "thief", "rare": True, "min_level": 18, "role": "generic", "resist": "resist_air",
     "primary": "agility", "weapon": "agility", "bonus": {"agility": 12, "crit_rate": 10, "crit_damage": 20, "resist_air": 16}},
    {"id": "farmyard", "name": "Farmyard", "region": "animal", "rare": False, "min_level": 15, "role": "melee", "resist": "resist_physical",
     "primary": "strength", "weapon": "strength", "bonus": {"strength": 8, "vitality": 4, "resist_physical": 8}},
    {"id": "stampede", "name": "Stampede", "region": "animal", "rare": True, "min_level": 22, "role": "generic", "resist": "resist_physical",
     "primary": "vitality", "weapon": "strength", "bonus": {"vitality": 14, "max_health": 40, "resist_physical": 18}},
    {"id": "pebblehide", "name": "Pebblehide", "region": "rock", "rare": False, "min_level": 20, "role": "shielder", "resist": "resist_earth",
     "primary": "vitality", "weapon": "strength", "bonus": {"vitality": 10, "resist_earth": 14, "max_health": 20}},
    {"id": "bedrock", "name": "Bedrock", "region": "rock", "rare": True, "min_level": 32, "role": "tank", "resist": "resist_earth",
     "primary": "vitality", "weapon": "strength", "bonus": {"vitality": 18, "resist_earth": 22, "max_health": 50, "movement": -0}},
    {"id": "tidewell", "name": "Tidewell", "region": "fish", "rare": False, "min_level": 22, "role": "healer", "resist": "resist_water",
     "primary": "wisdom", "weapon": "intelligence", "bonus": {"wisdom": 8, "resist_water": 12, "mp_max": 2}},
    {"id": "codfather", "name": "Codfather", "region": "fish", "rare": True, "min_level": 32, "role": "caster", "resist": "resist_water",
     "primary": "intelligence", "weapon": "intelligence", "bonus": {"intelligence": 14, "wisdom": 8, "resist_water": 20, "ap_max": 2}},
    {"id": "sapwood", "name": "Sapwood", "region": "tree", "rare": False, "min_level": 32, "role": "healer", "resist": "resist_earth",
     "primary": "wisdom", "weapon": "wisdom", "bonus": {"wisdom": 10, "resist_earth": 12, "max_health": 18}},
    {"id": "old_growth", "name": "Old Growth", "region": "tree", "rare": True, "min_level": 42, "role": "generic", "resist": "resist_earth",
     "primary": "wisdom", "weapon": "wisdom", "bonus": {"wisdom": 16, "intelligence": 8, "resist_earth": 20, "mp_max": 3}},
    {"id": "workshop", "name": "Workshop", "region": "craftsman", "rare": False, "min_level": 40, "role": "melee", "resist": "resist_fire",
     "primary": "strength", "weapon": "strength", "bonus": {"strength": 12, "resist_fire": 14, "power": 4}},
    {"id": "union_charter", "name": "Union Charter", "region": "craftsman", "rare": True, "min_level": 48, "role": "generic", "resist": "resist_fire",
     "primary": "power", "weapon": "strength", "bonus": {"strength": 10, "vitality": 10, "agility": 8, "resist_fire": 22, "power": 10, "max_health": 36}},
]

MATS = [
    ("scrap_iron", "Scrap Iron", "starter", "Bent offcuts from the quay smith."),
    ("dock_twine", "Dock Twine", "starter", "Salt-stiff cord used to lash crates."),
    ("bone_splinter", "Bone Splinter", "skeleton", "A pale shard that still wants to be a person."),
    ("grave_dust", "Grave Dust", "skeleton", "Fine grey powder from the grave border."),
    ("femur_shard", "Femur Shard", "skeleton", "Too thick for a flute, too light for a club."),
    ("rattle_bead", "Rattle Bead", "skeleton", "A hollow knuckle that clicks when shaken."),
    ("stolen_clasp", "Stolen Clasp", "thief", "Someone else's silver, still warm."),
    ("cutpurse_thread", "Cutpurse Thread", "thief", "Black thread that vanishes in poor light."),
    ("tax_ledger_scrap", "Tax Ledger Scrap", "thief", "A page of numbers that never add up kindly."),
    ("shadow_oil", "Shadow Oil", "thief", "Slicks a blade and a conscience alike."),
    ("horn_chip", "Horn Chip", "animal", "Chipped from something that charged first."),
    ("coarse_hide", "Coarse Hide", "animal", "Stiff, hairy, and unwilling to lie flat."),
    ("goose_down", "Goose Down", "animal", "Soft until you remember the goose."),
    ("war_tusk", "War Tusk", "animal", "Ivory with a grudge."),
    ("river_pebble", "River Pebble", "rock", "Worn smooth by water and spite."),
    ("granite_grit", "Granite Grit", "rock", "Sand that used to be a boulder."),
    ("moss_stone", "Moss Stone", "rock", "A rock that learned patience."),
    ("quarry_dust", "Quarry Dust", "rock", "The air of a cut hillside, bottled poorly."),
    ("fish_scale", "Fish Scale", "fish", "Iridescent and slightly insulted."),
    ("salt_pearl", "Salt Pearl", "fish", "A dull bead that tastes of tide."),
    ("kelp_fiber", "Kelp Fiber", "fish", "Green cord that never fully dries."),
    ("fishbone_needle", "Fishbone Needle", "fish", "Good for stitching, worse for stepping on."),
    ("heartwood_chip", "Heartwood Chip", "tree", "The oldest part of a very angry stump."),
    ("amber_sap", "Amber Sap", "tree", "Gold that used to be a wound."),
    ("bark_plate", "Bark Plate", "tree", "Armour the tree grew for itself."),
    ("leaf_gold", "Leaf Gold", "tree", "A leaf that refused to rot."),
    ("bent_nail", "Bent Nail", "craftsman", "Worked once. Will work again, loudly."),
    ("slag_chunk", "Slag Chunk", "craftsman", "What's left when the good metal leaves."),
    ("union_token", "Union Token", "craftsman", "Proof you showed up, or stole from someone who did."),
    ("brick_crumb", "Brick Crumb", "craftsman", "A corner of a wall that lost an argument."),
]

CONSUMABLES = [
    {"id": "greater_health_potion", "name": "Greater Health Potion", "desc": "A denser red. Restores a large amount of health.",
     "effect": 1, "heal": 90, "shield": 0, "mp": 0, "ap": 0, "damage": 0, "dtype": 0, "ap_cost": 4, "stack": 5, "min_level": 8, "buy": 48, "craft_level": 8,
     "kind": "consumable", "region": "starter", "color": (180, 40, 50)},
    {"id": "shield_tonic", "name": "Shield Tonic", "desc": "Bitter chalk. Adds a modest shield in battle.",
     "effect": 2, "heal": 0, "shield": 30, "mp": 0, "ap": 0, "damage": 0, "dtype": 0, "ap_cost": 4, "stack": 5, "min_level": 1, "buy": 28, "craft_level": 1,
     "kind": "consumable", "region": "starter", "color": (80, 140, 200)},
    {"id": "stamina_draught", "name": "Stamina Draught", "desc": "Restores a little AP and MP.",
     "effect": 3, "heal": 0, "shield": 0, "mp": 4, "ap": 4, "damage": 0, "dtype": 0, "ap_cost": 2, "stack": 5, "min_level": 1, "buy": 22, "craft_level": 1,
     "kind": "consumable", "region": "starter", "color": (200, 170, 60)},
    {"id": "rally_elixir", "name": "Rally Elixir", "desc": "A sharp sip that returns a burst of AP.",
     "effect": 3, "heal": 0, "shield": 0, "mp": 0, "ap": 8, "damage": 0, "dtype": 0, "ap_cost": 1, "stack": 5, "min_level": 10, "buy": 36, "craft_level": 10,
     "kind": "consumable", "region": "thief", "color": (220, 120, 40)},
    {"id": "earth_flask", "name": "Earth Flask", "desc": "Hurls packed grit. Earth damage.",
     "effect": 0, "heal": 0, "shield": 0, "mp": 0, "ap": 0, "damage": 28, "dtype": 1, "ap_cost": 5, "stack": 5, "min_level": 15, "buy": 40, "craft_level": 15,
     "kind": "consumable", "region": "rock", "color": (110, 90, 50), "target": 0, "max_range": 2},
    {"id": "water_flask", "name": "Water Flask", "desc": "A sealed tide. Water damage.",
     "effect": 0, "heal": 0, "shield": 0, "mp": 0, "ap": 0, "damage": 28, "dtype": 2, "ap_cost": 5, "stack": 5, "min_level": 20, "buy": 44, "craft_level": 20,
     "kind": "consumable", "region": "fish", "color": (40, 90, 180), "target": 0, "max_range": 2},
    {"id": "fire_flask", "name": "Fire Flask", "desc": "Do not shake. Fire damage.",
     "effect": 0, "heal": 0, "shield": 0, "mp": 0, "ap": 0, "damage": 32, "dtype": 3, "ap_cost": 5, "stack": 5, "min_level": 40, "buy": 60, "craft_level": 40,
     "kind": "consumable", "region": "craftsman", "color": (210, 70, 20), "target": 0, "max_range": 2},
    {"id": "air_flask", "name": "Air Flask", "desc": "A bottled gust. Air damage.",
     "effect": 0, "heal": 0, "shield": 0, "mp": 0, "ap": 0, "damage": 26, "dtype": 4, "ap_cost": 5, "stack": 5, "min_level": 10, "buy": 38, "craft_level": 10,
     "kind": "consumable", "region": "thief", "color": (160, 210, 230), "target": 0, "max_range": 2},
]

REGION_MATS = {
    "starter": ["scrap_iron", "dock_twine"],
    "skeleton": ["bone_splinter", "grave_dust", "femur_shard", "rattle_bead"],
    "thief": ["stolen_clasp", "cutpurse_thread", "tax_ledger_scrap", "shadow_oil"],
    "animal": ["horn_chip", "coarse_hide", "goose_down", "war_tusk"],
    "rock": ["river_pebble", "granite_grit", "moss_stone", "quarry_dust"],
    "fish": ["fish_scale", "salt_pearl", "kelp_fiber", "fishbone_needle"],
    "tree": ["heartwood_chip", "amber_sap", "bark_plate", "leaf_gold"],
    "craftsman": ["bent_nail", "slag_chunk", "union_token", "brick_crumb"],
}

COORDS = {
    "skeleton": [(-2, 0), (-2, 1), (-2, 2)],
    "thief": [(-1, 1), (-1, 2), (0, 1), (0, 2)],
    "animal": [(1, 2), (2, 2)],
    "rock": [(-2, -2), (-2, -1), (-1, -2), (-1, -1)],
    "fish": [(0, -2), (0, -1)],
    "tree": [(1, -2), (1, -1)],
    "craftsman": [(2, -2), (2, -1)],
}


def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)


def write_png(path, w, h, rgb, mark):
    if os.path.isfile(path) and os.path.getsize(path) > 2048:
        return
    r, g, b = rgb
    rows = []
    for y in range(h):
        row = [0]
        for x in range(w):
            edge = x < 6 or y < 6 or x >= w - 6 or y >= h - 6
            cr, cg, cb = (max(0, r - 40), max(0, g - 40), max(0, b - 40)) if edge else (r, g, b)
            if mark == "plus" and (abs(x - w // 2) < 8 or abs(y - h // 2) < 8) and 28 < x < w - 28 and 28 < y < h - 28:
                cr, cg, cb = (255, 255, 255)
            if mark == "mat" and 40 < x < w - 40 and 40 < y < h - 40:
                cr, cg, cb = (min(255, cr + 30), min(255, cg + 30), min(255, cb + 30))
            if mark == "gear" and ((x - w // 2) ** 2 + (y - h // 2) ** 2) < 28 ** 2:
                cr, cg, cb = (240, 240, 230)
            row.extend([cr, cg, cb, 255])
        rows.append(bytes(row))
    raw = b"".join(rows)
    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", ihdr))
        f.write(chunk(b"IDAT", zlib.compress(raw, 9)))
        f.write(chunk(b"IEND", b""))


def tres_path(rel):
    return f"res://data/models/world/items/{rel}"


def icon_path(stem):
    return f"res://assets/textures/ui/icons/items/{stem}.png"


def write_item(rel, fields):
    path = os.path.join(ITEMS, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    mods = fields.get("stat_modifiers", {})
    if mods:
        inner = ", ".join(f'"{k}": {v}' for k, v in mods.items())
        mod_s = "{ " + inner + " }"
    else:
        mod_s = "{  }"
    lines = [
        '[gd_resource type="Resource" script_class="ItemResource" load_steps=2 format=3]',
        "",
        f'[ext_resource type="Script" uid="{SCRIPT_UID}" path="{SCRIPT_PATH}" id="1_item"]',
        "",
        "[resource]",
        'script = ExtResource("1_item")',
        f'item_name = "{fields["item_name"]}"',
        f'icon = "{fields["icon"]}"',
        f'description = "{fields["description"]}"',
        f'item_type = {fields["item_type"]}',
        f'min_level = {fields.get("min_level", 1)}',
        f'set_id = "{fields.get("set_id", "")}"',
        f'buy_price = {fields.get("buy_price", 0)}',
        f'sell_price = {fields.get("sell_price", 0)}',
        f'region = "{fields.get("region", "")}"',
        f'equip_slot = {fields.get("equip_slot", 1)}',
        f"stat_modifiers = {mod_s}",
        "granted_spell = null",
        f'target_type = {fields.get("target_type", 1)}',
        f'effect_type = {fields.get("effect_type", 1)}',
        f'ap_cost = {fields.get("ap_cost", 0)}',
        f'min_range = {fields.get("min_range", 0)}',
        f'max_range = {fields.get("max_range", 0)}',
        f'damage = {fields.get("damage", 0)}',
        f'damage_type = {fields.get("damage_type", 0)}',
        f'heal_amount = {fields.get("heal_amount", 0)}',
        f'shield_amount = {fields.get("shield_amount", 0)}',
        f'mp_amount = {fields.get("mp_amount", 0)}',
        f'ap_amount = {fields.get("ap_amount", 0)}',
        f'max_stack = {fields.get("max_stack", 1)}',
        "",
    ]
    with open(path, "w") as f:
        f.write("\n".join(lines))


def piece_stats(s, slot_i):
    rare = 2 if s["rare"] else 1
    lv = s["min_level"]
    scale = 1 + lv // 10
    n = rare * scale
    resist = s["resist"]
    primary = s["primary"]
    weapon = s["weapon"]
    if slot_i == 0:
        stats = {weapon: 3 * n, "power": 1 * n}
    elif slot_i == 1:
        stats = {primary: 2 * n, resist: 2 * n, "max_health": 6 * n}
    elif slot_i == 2:
        stats = {primary: 3 * n, "max_health": 10 * n, resist: 3 * n}
    elif slot_i in (3, 4):
        stats = {primary: 1 * n, resist: 1 * n}
        if s["role"] == "ranged":
            stats["agility"] = stats.get("agility", 0) + n
        if s["role"] == "healer":
            stats["wisdom"] = stats.get("wisdom", 0) + n
    elif slot_i == 5:
        stats = {"vitality": 2 * n, "max_health": 8 * n}
    else:
        stats = {"agility": 1 * n, "movement": 0}
        if s["role"] in ("ranged", "generic"):
            stats["agility"] = 2 * n
        else:
            stats["vitality"] = 1 * n
    clean = {}
    for k, v in stats.items():
        if v == 0:
            continue
        clean[k] = int(v) if k not in ("resist_physical", "resist_earth", "resist_water", "resist_fire", "resist_air", "crit_rate", "crit_damage") else float(v)
    return clean


def main():
    recipes = []
    set_catalog = {}
    os.makedirs(ICON_DIR, exist_ok=True)
    os.makedirs(os.path.join(ITEMS, "equipment"), exist_ok=True)
    os.makedirs(os.path.join(ITEMS, "materials"), exist_ok=True)
    os.makedirs(os.path.join(ITEMS, "consumables"), exist_ok=True)
    os.makedirs(os.path.join(ITEMS, "quest"), exist_ok=True)

    for mid, name, region, desc in MATS:
        stem = mid
        write_png(os.path.join(ICON_DIR, f"{stem}.png"), 128, 128, REGION_COLORS[region], "mat")
        buy = 6 if region == "starter" else 10 + {"skeleton": 0, "thief": 4, "animal": 6, "rock": 8, "fish": 8, "tree": 12, "craftsman": 14}[region]
        write_item(f"materials/{mid}.tres", {
            "item_name": name,
            "icon": icon_path(stem),
            "description": desc,
            "item_type": 2,
            "min_level": 1,
            "buy_price": buy,
            "sell_price": max(1, buy * 2 // 5),
            "region": region,
            "max_stack": 99,
        })

    write_png(os.path.join(ICON_DIR, "sealed_letter.png"), 128, 128, REGION_COLORS["quest"], "plus")
    write_item("quest/sealed_letter.tres", {
        "item_name": "Sealed Letter",
        "icon": icon_path("sealed_letter"),
        "description": "A folded letter tied with palace thread. Not for sale.",
        "item_type": 3,
        "min_level": 1,
        "buy_price": 0,
        "sell_price": 0,
        "region": "starter",
        "max_stack": 1,
    })

    for s in SETS:
        set_catalog[s["id"]] = {"name": s["name"], "bonus": s["bonus"], "region": s["region"], "rare": s["rare"]}
        mats = REGION_MATS[s["region"]]
        color = REGION_COLORS[s["region"]]
        if s["rare"]:
            color = tuple(min(255, c + 40) for c in color)
        for slot_i, slot_label, slot_file in SLOTS:
            stem = f"{s['id']}_{slot_file}"
            write_png(os.path.join(ICON_DIR, f"{stem}.png"), 128, 128, color, "gear")
            stats = piece_stats(s, slot_i)
            buy = 0 if s["rare"] else 18 + s["min_level"] * 6 + slot_i * 2
            sell = 0 if s["rare"] else max(4, buy * 2 // 5)
            rel = f"equipment/{s['id']}/{slot_file}.tres"
            write_item(rel, {
                "item_name": f"{s['name']} {slot_label}",
                "icon": icon_path(stem),
                "description": f"{'Rare' if s['rare'] else 'Common'} {s['region']} panoply piece. Requires level {s['min_level']}.",
                "item_type": 0,
                "min_level": s["min_level"],
                "set_id": s["id"],
                "buy_price": buy,
                "sell_price": sell,
                "region": s["region"],
                "equip_slot": slot_i,
                "stat_modifiers": stats,
                "max_stack": 1,
            })
            qty0 = 3 if s["rare"] else 2
            qty1 = 2 if s["rare"] else 1
            fils = 12 + s["min_level"] * (4 if s["rare"] else 2)
            recipes.append({
                "id": f"craft_{s['id']}_{slot_file}",
                "kind": "equipment",
                "result": tres_path(rel),
                "qty": 1,
                "craft_level": s["min_level"],
                "fils_cost": fils,
                "ingredients": [
                    {"item": tres_path(f"materials/{mats[0]}.tres"), "qty": qty0},
                    {"item": tres_path(f"materials/{mats[1]}.tres"), "qty": qty1},
                    {"item": tres_path(f"materials/{mats[2]}.tres"), "qty": 1},
                ],
            })

    for c in CONSUMABLES:
        write_png(os.path.join(ICON_DIR, f"{c['id']}.png"), 128, 128, c["color"], "plus")
        rel = f"consumables/{c['id']}.tres"
        write_item(rel, {
            "item_name": c["name"],
            "icon": icon_path(c["id"]),
            "description": c["desc"],
            "item_type": 1,
            "min_level": c["min_level"],
            "buy_price": c["buy"],
            "sell_price": max(4, c["buy"] * 2 // 5),
            "region": c["region"],
            "target_type": c.get("target", 1),
            "effect_type": c["effect"],
            "ap_cost": c["ap_cost"],
            "max_range": c.get("max_range", 0),
            "damage": c["damage"],
            "damage_type": c["dtype"],
            "heal_amount": c["heal"],
            "shield_amount": c["shield"],
            "mp_amount": c["mp"],
            "ap_amount": c["ap"],
            "max_stack": c["stack"],
        })
        mats = REGION_MATS.get(c["region"], REGION_MATS["starter"])
        recipes.append({
            "id": f"craft_{c['id']}",
            "kind": "consumable",
            "result": tres_path(rel),
            "qty": 1,
            "craft_level": c["craft_level"],
            "fils_cost": max(4, c["buy"] // 3),
            "ingredients": [
                {"item": tres_path("materials/dock_twine.tres"), "qty": 1},
                {"item": tres_path(f"materials/{mats[0]}.tres"), "qty": 2},
            ],
        })

    recipes.append({
        "id": "craft_health_potion",
        "kind": "consumable",
        "result": "res://data/models/world/items/health_potion.tres",
        "qty": 1,
        "craft_level": 1,
        "fils_cost": 6,
        "ingredients": [
            {"item": tres_path("materials/dock_twine.tres"), "qty": 1},
            {"item": tres_path("materials/scrap_iron.tres"), "qty": 1},
        ],
    })

    with open(os.path.join(ITEMS, "recipes.json"), "w") as f:
        json.dump(recipes, f, indent=2)
        f.write("\n")
    with open(os.path.join(ITEMS, "sets.json"), "w") as f:
        json.dump(set_catalog, f, indent=2)
        f.write("\n")

    tables = {}
    coord_map = {}
    for region, mats in REGION_MATS.items():
        if region == "starter":
            continue
        rows = [{"item": tres_path(f"materials/{m}.tres"), "chance": 0.38} for m in mats]
        good = [s for s in SETS if s["region"] == region and not s["rare"]][0]
        rows.append({"item": tres_path(f"equipment/{good['id']}/weapon.tres"), "chance": 0.04})
        tables[region] = rows
        for x, y in COORDS[region]:
            coord_map[f"{x}_{y}"] = region
    with open(os.path.join(ITEMS, "region_loot.json"), "w") as f:
        json.dump({"tables": tables, "coords": coord_map}, f, indent=2)
        f.write("\n")
    print(f"wrote {len(SETS)} sets, {len(MATS)} mats, {len(CONSUMABLES)} consumables, {len(recipes)} recipes")


if __name__ == "__main__":
    main()
