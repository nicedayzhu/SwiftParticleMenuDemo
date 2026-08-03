#!/usr/bin/env python3
"""Extract a private SMB render pack from a user-owned iNES ROM.

The Nintendo ROM and every generated image stay under
``smb_asset_source/``, which is ignored by this repository.  This
wrapper deliberately reuses the CHR layout tables and metatile mapping from
the pinned ``aydenspringer/super-mario-bros-in-godot`` checkout instead of
embedding copied artwork in source control.
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import importlib.util
import json
import pathlib
import re
import subprocess
import sys
from collections.abc import Iterable
from typing import Any

from PIL import Image, ImageDraw


REFERENCE_COMMIT = "97295a82de334b118ce88781b490c6afcc4cdd3c"
EXPECTED_PRG_BANKS = 2
EXPECTED_CHR_BANKS = 1
THEMES = ("overworld", "underground", "castle", "water")
THEME_INDEX = {name: index for index, name in enumerate(THEMES)}
HUD_WHITE_NES_INDEX = 0x30
THEME_CLEAR = {
    "overworld": (148, 148, 255, 255),
    "underground": (0, 0, 0, 255),
    "castle": (0, 0, 0, 255),
    "water": (148, 148, 255, 255),
}
LAYER_PALETTE = {
    "background": (4, 5, 6, 7),
    "scenery": (12, 13, 6, 14),
    "atmospheric": (17, 18, 20, 19),
    "red_enemies": (27, 27, 27, 27),
}

# Dynamic scenes in level_builder.gd that are not direct TileMap atlas cells.
# Values are (atlas x, atlas y, width, height, palette family).
SCENE_METATILES: dict[int, tuple[int, int, int, int, str]] = {
    12: (48, 112, 16, 16, "scenery"),
    **{mid: (16, 0, 16, 16, "background") for mid in range(81, 90)},
    **{mid: (32, 0, 16, 16, "background") for mid in range(90, 97)},
    100: (112, 0, 16, 16, "background"),
    101: (128, 0, 16, 16, "background"),
    102: (144, 0, 16, 16, "background"),
    136: (0, 208, 16, 16, "scenery"),
    192: (192, 80, 16, 16, "gold"),
    193: (192, 80, 16, 16, "gold"),
    194: (240, 80, 16, 16, "gold"),
    195: (256, 80, 16, 16, "gold"),
    196: (48, 0, 16, 16, "gold"),
    197: (272, 112, 16, 16, "red_enemies"),
}

# Palette-1 metatiles omitted by the Godot reference's direct TileMap map.
# The four CHR indices are stored in the original ROM's column-major order:
# top-left, bottom-left, top-right, bottom-right.
ROM_METATILES: dict[int, tuple[int, int, int, int]] = {
    68: (0x24, 0x24, 0x24, 0x24),   # balance-rope blank
    99: (0xC1, 0x24, 0xC1, 0x24),   # bridge
    103: (0x24, 0x24, 0x24, 0x24),  # jumpspring blank
    104: (0x24, 0x47, 0x24, 0x47),  # jumpspring half brick
    107: (0x86, 0x8A, 0x87, 0x8B),  # underwater pipe top
    108: (0x8E, 0x91, 0x8F, 0x92),  # underwater pipe bottom
}

SEMANTIC_TILE_SPECS = {
    "Empty": None,
    "Ground": (0, 0, 16, 16, 4),
    "Brick": (32, 0, 16, 16, 4),
    # Standalone course coins are metatiles $c2/$c3 in the original stream.
    # Keep a semantic fallback frame even though exact expanded levels normally
    # resolve their themed $c2/$c3 frame through tileFrameSequences.
    "Coin": (240, 80, 16, 16, 8),
    "QuestionCoin": (192, 80, 16, 16, 8),
    "QuestionPower": (192, 80, 16, 16, 8),
    "HiddenCoin": None,
    "HiddenOneUp": None,
    "UsedBlock": (48, 0, 16, 16, 8),
    "HardBlock": (0, 16, 16, 16, 4),
    "Pipe": (96, 176, 16, 16, 12),
    "FlagPole": (32, 128, 16, 16, 12),
    "Castle": (112, 80, 16, 16, 12),
}

SPRITE_KEYS = (
    "PlayerSmallIdleRight",
    "PlayerSmallIdleLeft",
    "PlayerSmallRun1Right",
    "PlayerSmallRun1Left",
    "PlayerSmallRun2Right",
    "PlayerSmallRun2Left",
    "PlayerSmallRun3Right",
    "PlayerSmallRun3Left",
    "PlayerSmallJumpRight",
    "PlayerSmallJumpLeft",
    "PlayerLargeIdleRight",
    "PlayerLargeIdleLeft",
    "PlayerLargeRun1Right",
    "PlayerLargeRun1Left",
    "PlayerLargeRun2Right",
    "PlayerLargeRun2Left",
    "PlayerLargeRun3Right",
    "PlayerLargeRun3Left",
    "PlayerLargeJumpRight",
    "PlayerLargeJumpLeft",
    "PlayerFireIdleRight",
    "PlayerFireIdleLeft",
    "PlayerFireRun1Right",
    "PlayerFireRun1Left",
    "PlayerFireRun2Right",
    "PlayerFireRun2Left",
    "PlayerFireRun3Right",
    "PlayerFireRun3Left",
    "PlayerFireJumpRight",
    "PlayerFireJumpLeft",
    "PlayerSmallSwim1Right",
    "PlayerSmallSwim1Left",
    "PlayerSmallSwim2Right",
    "PlayerSmallSwim2Left",
    "PlayerSmallSwim3Right",
    "PlayerSmallSwim3Left",
    "PlayerLargeSwim1Right",
    "PlayerLargeSwim1Left",
    "PlayerLargeSwim2Right",
    "PlayerLargeSwim2Left",
    "PlayerLargeSwim3Right",
    "PlayerLargeSwim3Left",
    "PlayerFireSwim1Right",
    "PlayerFireSwim1Left",
    "PlayerFireSwim2Right",
    "PlayerFireSwim2Left",
    "PlayerFireSwim3Right",
    "PlayerFireSwim3Left",
    "PlayerSmallFlagpole1",
    "PlayerSmallFlagpole2",
    "PlayerSmallFlagpoleTurn",
    "PlayerLargeFlagpole1",
    "PlayerLargeFlagpole2",
    "PlayerLargeFlagpoleTurn",
    "PlayerFireFlagpole1",
    "PlayerFireFlagpole2",
    "PlayerFireFlagpoleTurn",
    "PlayerDeath",
    "GoombaWalk1",
    "GoombaWalk2",
    "GoombaSquashed",
    "KoopaWalk1Left",
    "KoopaWalk1Right",
    "KoopaWalk2Left",
    "KoopaWalk2Right",
    "KoopaShell",
    "KoopaRedWalk1Left",
    "KoopaRedWalk1Right",
    "KoopaRedWalk2Left",
    "KoopaRedWalk2Right",
    "KoopaRedShell",
    "ParatroopaGreen1Left",
    "ParatroopaGreen1Right",
    "ParatroopaGreen2Left",
    "ParatroopaGreen2Right",
    "ParatroopaRed1Left",
    "ParatroopaRed1Right",
    "ParatroopaRed2Left",
    "ParatroopaRed2Right",
    "BuzzyWalk1",
    "BuzzyWalk2",
    "BuzzyShell",
    "Blooper1",
    "Blooper2",
    "CheepGreen1Left",
    "CheepGreen1Right",
    "CheepGreen2Left",
    "CheepGreen2Right",
    "CheepRed1Left",
    "CheepRed1Right",
    "CheepRed2Left",
    "CheepRed2Right",
    "HammerBro1Left",
    "HammerBro1Right",
    "HammerBro2Left",
    "HammerBro2Right",
    "Lakitu",
    "LakituDuck",
    "Spiny1Left",
    "Spiny1Right",
    "Spiny2Left",
    "Spiny2Right",
    "SpinyEgg1",
    "SpinyEgg2",
    "Piranha1",
    "Piranha2",
    "Podoboo",
    "BowserOpen1Left",
    "BowserOpen1Right",
    "BowserOpen2Left",
    "BowserOpen2Right",
    "BowserClosed1Left",
    "BowserClosed1Right",
    "BowserClosed2Left",
    "BowserClosed2Right",
    "BulletBillLeft",
    "BulletBillRight",
    "Spring1",
    "Spring2",
    "Spring3",
    "Toad",
    "Princess",
    "Platform",
    "Mushroom",
    "FireFlower1",
    "FireFlower2",
    "Star1",
    "Star2",
    "OneUp",
    "Coin1",
    "Coin2",
    "Coin3",
    "BrickPiece",
    "Vine",
    "Hammer",
    "Fireball1",
    "Fireball2",
    "GoalFlag",
    "CastleFlag",
    "Firework1",
    "Firework2",
    "Firework3",
    "Score100",
    "Score400",
    "Score800",
    "Score2000",
    "Score5000",
)


def parse_args() -> argparse.Namespace:
    project_root = pathlib.Path(__file__).resolve().parent.parent
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--rom",
        type=pathlib.Path,
        default=project_root / "smb_asset_source" / "rom" / "smb.nes",
    )
    parser.add_argument(
        "--reference",
        type=pathlib.Path,
        default=project_root / ".external" / "super-mario-bros-in-godot",
    )
    parser.add_argument(
        "--output",
        type=pathlib.Path,
        default=project_root / "smb_asset_source",
    )
    parser.add_argument(
        "--campaign",
        type=pathlib.Path,
        default=project_root / "smb_campaign.local.json",
        help="Private local runtime campaign generated from the extracted 1-1 data.",
    )
    parser.add_argument(
        "--allow-reference-version-mismatch",
        action="store_true",
        help="Use an unpinned reference checkout (results may not be reproducible).",
    )
    return parser.parse_args()


def sha256(path: pathlib.Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest().upper()


def validate_rom(path: pathlib.Path) -> dict[str, Any]:
    data = path.read_bytes()
    if len(data) < 16 or data[:4] != b"NES\x1a":
        raise ValueError(f"{path} is not an iNES ROM")

    prg_banks = data[4]
    chr_banks = data[5]
    has_trainer = (data[6] & 0x04) != 0
    mapper = (data[6] >> 4) | (data[7] & 0xF0)
    expected_size = (
        16
        + (512 if has_trainer else 0)
        + prg_banks * 16_384
        + chr_banks * 8_192
    )
    if prg_banks != EXPECTED_PRG_BANKS or chr_banks != EXPECTED_CHR_BANKS:
        raise ValueError(
            "Expected an SMB NROM image with 2 PRG banks and 1 CHR bank; "
            f"got PRG={prg_banks}, CHR={chr_banks}."
        )
    if mapper != 0:
        raise ValueError(f"Expected mapper 0 (NROM); got mapper {mapper}.")
    if len(data) < expected_size:
        raise ValueError(
            f"ROM is truncated: {len(data)} bytes, expected at least {expected_size}."
        )
    return {
        "sha256": sha256(path),
        "size": len(data),
        "prgBanks": prg_banks,
        "chrBanks": chr_banks,
        "mapper": mapper,
        "hasTrainer": has_trainer,
    }


def get_reference_commit(reference: pathlib.Path) -> str:
    result = subprocess.run(
        ["git", "-C", str(reference), "rev-parse", "HEAD"],
        check=True,
        capture_output=True,
        text=True,
    )
    return result.stdout.strip()


def import_reference_module(path: pathlib.Path, name: str) -> Any:
    spec = importlib.util.spec_from_file_location(name, path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Cannot import reference module: {path}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def save_png(image: Image.Image, path: pathlib.Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path, format="PNG", optimize=True)


def pad_sprite(image: Image.Image, *, x: int | None = None) -> Image.Image:
    canvas = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    target_x = (32 - image.width) // 2 if x is None else x
    target_y = 32 - image.height
    canvas.alpha_composite(image, (target_x, target_y))
    return canvas


def flipped(image: Image.Image) -> Image.Image:
    return image.transpose(Image.Transpose.FLIP_LEFT_RIGHT)


def colorize_indexed(
    indexed: Image.Image,
    palette_id: int,
    palette_records: dict[int, list[int]],
    nes_palette: list[tuple[int, int, int]],
) -> Image.Image:
    indices = palette_records[palette_id]
    result = Image.new("RGBA", indexed.size, (0, 0, 0, 0))
    source = indexed.convert("RGBA")
    source_pixels = source.load()
    target_pixels = result.load()
    for y in range(source.height):
        for x in range(source.width):
            red, _green, _blue, alpha = source_pixels[x, y]
            if alpha < 128:
                continue
            value = 1 if red < 115 else 2 if red < 220 else 3
            color = nes_palette[indices[value] & 0x3F]
            target_pixels[x, y] = (*color, 255)
    return result


def colorize_monochrome(
    indexed: Image.Image,
    color: tuple[int, int, int],
) -> Image.Image:
    result = Image.new("RGBA", indexed.size, (0, 0, 0, 0))
    source = indexed.convert("RGBA")
    source_pixels = source.load()
    target_pixels = result.load()
    for y in range(source.height):
        for x in range(source.width):
            _red, _green, _blue, alpha = source_pixels[x, y]
            if alpha >= 128:
                target_pixels[x, y] = (*color, 255)
    return result


def load_palette_records(path: pathlib.Path) -> dict[int, list[int]]:
    records = json.loads(path.read_text(encoding="utf-8"))
    return {int(record["id"]): list(record["nes_indices"]) for record in records}


def parse_metatile_map(path: pathlib.Path) -> dict[int, tuple[int, int, str]]:
    text = path.read_text(encoding="utf-8")
    direct_entry = re.compile(
        r'^\s*(\d+):\s*\[(\d+),\s*(\d+),\s*&"([^"]+)"\],?\s*$',
        re.MULTILINE,
    )
    return {
        int(match.group(1)): (
            int(match.group(2)),
            int(match.group(3)),
            match.group(4),
        )
        for match in direct_entry.finditer(text)
    }


def iter_level_json(reference: pathlib.Path) -> Iterable[pathlib.Path]:
    level_dir = reference / "data" / "levels"
    for path in sorted(level_dir.glob("*.json")):
        if path.stem.startswith(("bonus_", "bonus-", "misc-")) or re.fullmatch(
            r"[1-8]-[1-4]", path.stem
        ):
            yield path


def load_level_sources(reference: pathlib.Path) -> list[dict[str, Any]]:
    levels: list[dict[str, Any]] = []
    seen: set[str] = set()
    for path in iter_level_json(reference):
        level_id = path.stem
        if level_id in seen:
            continue
        data = json.loads(path.read_text(encoding="utf-8"))
        if "grid" not in data or "area_type_name" not in data:
            continue
        seen.add(level_id)
        data["_id"] = level_id
        data["_source"] = path
        levels.append(data)
    return levels


def palette_for_family(family: str, theme: str) -> int:
    theme_id = THEME_INDEX[theme]
    if family == "gold":
        return 8 + theme_id
    return LAYER_PALETTE[family][theme_id]


def render_metatile(
    metatile_id: int,
    theme: str,
    chr_data: bytes,
    extractor: Any,
    indexed_atlas: Image.Image,
    direct_map: dict[int, tuple[int, int, str]],
    palette_records: dict[int, list[int]],
    nes_palette: list[tuple[int, int, int]],
) -> Image.Image:
    if metatile_id == 0:
        return Image.new("RGBA", (16, 16), (0, 0, 0, 0))

    if metatile_id in direct_map:
        atlas_x, atlas_y, family = direct_map[metatile_id]
        box = (atlas_x * 16, atlas_y * 16, atlas_x * 16 + 16, atlas_y * 16 + 16)
        indexed = indexed_atlas.crop(box)
        palette_id = palette_for_family(family, theme)
        return colorize_indexed(indexed, palette_id, palette_records, nes_palette)

    if metatile_id in SCENE_METATILES:
        x, y, width, height, family = SCENE_METATILES[metatile_id]
        indexed = indexed_atlas.crop((x, y, x + width, y + height))
        palette_id = palette_for_family(family, theme)
        return colorize_indexed(indexed, palette_id, palette_records, nes_palette)

    if metatile_id in ROM_METATILES:
        palette_id = palette_for_family("background", theme)
        palette = palette_records[palette_id]
        image = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        positions = ((0, 0), (0, 8), (8, 0), (8, 8))
        for tile_index, position in zip(
            ROM_METATILES[metatile_id],
            positions,
            strict=True,
        ):
            pixels = extractor.decode_tile(
                chr_data,
                tile_index,
                is_bg=True,
            )
            tile = extractor.render_tile(pixels, palette)
            image.alpha_composite(tile, position)
        return image

    # A transparent frame is safer than substituting unrelated artwork.  The
    # unresolved ID remains listed in extraction_report.json for follow-up.
    return Image.new("RGBA", (16, 16), (0, 0, 0, 0))


def export_metatiles(
    output: pathlib.Path,
    levels: list[dict[str, Any]],
    chr_data: bytes,
    extractor: Any,
    indexed_atlas: Image.Image,
    direct_map: dict[int, tuple[int, int, str]],
    palette_records: dict[int, list[int]],
    nes_palette: list[tuple[int, int, int]],
) -> tuple[dict[str, str], list[str]]:
    files: dict[str, str] = {}
    unresolved: set[str] = set()
    ids_by_theme: dict[str, set[int]] = {theme: {0} for theme in THEMES}
    for level in levels:
        theme = str(level["area_type_name"]).lower()
        if theme not in ids_by_theme:
            continue
        ids_by_theme[theme].update(
            int(value) for row in level["grid"] for value in row
        )

    for theme in THEMES:
        for metatile_id in sorted(ids_by_theme[theme]):
            key = f"{theme}:{metatile_id}"
            relative = pathlib.Path("generated") / "metatiles" / theme / f"{metatile_id:03d}.png"
            image = render_metatile(
                metatile_id,
                theme,
                chr_data,
                extractor,
                indexed_atlas,
                direct_map,
                palette_records,
                nes_palette,
            )
            if (
                metatile_id != 0
                and metatile_id not in direct_map
                and metatile_id not in SCENE_METATILES
                and metatile_id not in ROM_METATILES
            ):
                unresolved.add(key)
            save_png(image, output / relative)
            files[key] = relative.as_posix()
    return files, sorted(unresolved)


def render_colored_frame(
    extractor: Any,
    animation_table: dict[str, Any],
    name: str,
    frame: int,
    chr_data: bytes,
    palette: list[int],
) -> Image.Image:
    definition = animation_table[name]
    slots = definition["frames"][frame] if isinstance(definition, dict) else definition[frame]
    return extractor.render_frame(slots, chr_data, palette)


def export_sprites(
    output: pathlib.Path,
    chr_data: bytes,
    indexed_atlas: Image.Image,
    palette_records: dict[int, list[int]],
    extractor: Any,
    sprite_data: Any,
    nes_palette: list[tuple[int, int, int]],
) -> dict[str, str]:
    mario_palette = palette_records[21]
    fire_palette = palette_records[23]
    dark_enemy_palette = list(extractor.SPRITE_PALETTES["overworld"][3])
    green_enemy_palette = list(extractor.SPRITE_PALETTES["overworld"][1])
    red_enemy_palette = list(extractor.SPRITE_PALETTES["overworld"][2])

    def player(name: str, frame: int, palette: list[int]) -> Image.Image:
        return pad_sprite(
            extractor.render_frame(
                sprite_data.PLAYER_ANIMATIONS[name][frame],
                chr_data,
                palette,
            )
        )

    def actor(name: str, frame: int, palette: list[int]) -> Image.Image:
        return pad_sprite(
            render_colored_frame(
                extractor,
                sprite_data.ACTOR_ANIMATIONS,
                name,
                frame,
                chr_data,
                palette,
            )
        )

    images: dict[str, Image.Image] = {}
    for power_name, palette, idle_name, run_name, jump_name in (
        ("Small", mario_palette, "stand_small", "walk_small", "jump_small"),
        ("Large", mario_palette, "stand_large", "walk_large", "jump_large"),
        ("Fire", fire_palette, "stand_large", "walk_large", "jump_large"),
    ):
        right_idle = player(idle_name, 0, palette)
        images[f"Player{power_name}IdleRight"] = right_idle
        images[f"Player{power_name}IdleLeft"] = flipped(right_idle)
        for index in range(3):
            right_run = player(run_name, index, palette)
            images[f"Player{power_name}Run{index + 1}Right"] = right_run
            images[f"Player{power_name}Run{index + 1}Left"] = flipped(right_run)
        right_jump = player(jump_name, 0, palette)
        images[f"Player{power_name}JumpRight"] = right_jump
        images[f"Player{power_name}JumpLeft"] = flipped(right_jump)
        swim_name = (
            "swim_small" if power_name == "Small" else "swim_large"
        )
        for index in range(3):
            right_swim = player(swim_name, index, palette)
            images[f"Player{power_name}Swim{index + 1}Right"] = right_swim
            images[f"Player{power_name}Swim{index + 1}Left"] = flipped(
                right_swim
            )
        climb_name = (
            "climb_small" if power_name == "Small" else "climb_large"
        )
        flagpole_1 = player(climb_name, 0, palette)
        flagpole_2 = player(climb_name, 1, palette)
        images[f"Player{power_name}Flagpole1"] = flagpole_1
        images[f"Player{power_name}Flagpole2"] = flagpole_2
        images[f"Player{power_name}FlagpoleTurn"] = flipped(flagpole_1)

    images["PlayerDeath"] = player("death_small", 0, mario_palette)
    goomba = actor("goomba", 0, dark_enemy_palette)
    images["GoombaWalk1"] = goomba
    images["GoombaWalk2"] = flipped(goomba)
    images["GoombaSquashed"] = actor(
        "goomba_stomped", 0, dark_enemy_palette
    )

    koopa_1 = actor("koopa", 0, green_enemy_palette)
    koopa_2 = actor("koopa", 1, green_enemy_palette)
    images["KoopaWalk1Right"] = koopa_1
    images["KoopaWalk1Left"] = flipped(koopa_1)
    images["KoopaWalk2Right"] = koopa_2
    images["KoopaWalk2Left"] = flipped(koopa_2)
    images["KoopaShell"] = actor("koopa_stun", 0, green_enemy_palette)
    red_koopa_1 = actor("koopa", 0, red_enemy_palette)
    red_koopa_2 = actor("koopa", 1, red_enemy_palette)
    images["KoopaRedWalk1Right"] = red_koopa_1
    images["KoopaRedWalk1Left"] = flipped(red_koopa_1)
    images["KoopaRedWalk2Right"] = red_koopa_2
    images["KoopaRedWalk2Left"] = flipped(red_koopa_2)
    images["KoopaRedShell"] = actor(
        "koopa_stun",
        0,
        red_enemy_palette,
    )

    green_para_1 = actor("koopa_para", 0, green_enemy_palette)
    green_para_2 = actor("koopa_para", 1, green_enemy_palette)
    red_para_1 = actor("koopa_para", 0, red_enemy_palette)
    red_para_2 = actor("koopa_para", 1, red_enemy_palette)
    for color, first, second in (
        ("Green", green_para_1, green_para_2),
        ("Red", red_para_1, red_para_2),
    ):
        images[f"Paratroopa{color}1Right"] = first
        images[f"Paratroopa{color}1Left"] = flipped(first)
        images[f"Paratroopa{color}2Right"] = second
        images[f"Paratroopa{color}2Left"] = flipped(second)

    def actor_auto(name: str, frame: int = 0) -> Image.Image:
        definition = sprite_data.ACTOR_ANIMATIONS[name]
        palette = definition.get("custom_palette")
        if palette is None:
            palette = extractor.SPRITE_PALETTES["overworld"][
                int(definition["palette"])
            ]
        return actor(name, frame, list(palette))

    for key, name, frame in (
        ("BuzzyWalk1", "buzzy", 0),
        ("BuzzyWalk2", "buzzy", 1),
        ("BuzzyShell", "buzzy_stun", 0),
        ("Blooper1", "blooper", 0),
        ("Blooper2", "blooper", 1),
        ("CheepGreen1Right", "cheep", 0),
        ("CheepGreen2Right", "cheep", 1),
        ("HammerBro1Right", "hammer_bro_a", 0),
        ("HammerBro2Right", "hammer_bro_a", 1),
        ("Lakitu", "lakitu", 0),
        ("LakituDuck", "lakitu_duck", 0),
        ("Spiny1Right", "spiny", 0),
        ("Spiny2Right", "spiny", 1),
        ("SpinyEgg1", "spiny_egg", 0),
        ("SpinyEgg2", "spiny_egg", 1),
        ("Piranha1", "piranha", 0),
        ("Piranha2", "piranha", 1),
        ("Podoboo", "podoboo", 0),
        ("BulletBillRight", "bullet", 0),
        ("Spring1", "spring_a", 0),
        ("Spring2", "spring_b", 0),
        ("Spring3", "spring_c", 0),
        ("Toad", "toad", 0),
        ("Princess", "princess", 0),
    ):
        images[key] = actor_auto(name, frame)

    for first_key, second_key in (
        ("CheepGreen1Right", "CheepGreen1Left"),
        ("CheepGreen2Right", "CheepGreen2Left"),
        ("HammerBro1Right", "HammerBro1Left"),
        ("HammerBro2Right", "HammerBro2Left"),
        ("Spiny1Right", "Spiny1Left"),
        ("Spiny2Right", "Spiny2Left"),
        ("BulletBillRight", "BulletBillLeft"),
    ):
        images[second_key] = flipped(images[first_key])

    # Red cheep-cheeps use the red sprite palette with the same CHR layout.
    for frame in range(2):
        right = actor("cheep", frame, red_enemy_palette)
        images[f"CheepRed{frame + 1}Right"] = right
        images[f"CheepRed{frame + 1}Left"] = flipped(right)

    def bowser_frame(mouth: str, step: str) -> Image.Image:
        canvas = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
        mouth_image = render_colored_frame(
            extractor,
            sprite_data.ACTOR_ANIMATIONS,
            mouth,
            0,
            chr_data,
            green_enemy_palette,
        )
        step_image = render_colored_frame(
            extractor,
            sprite_data.ACTOR_ANIMATIONS,
            step,
            0,
            chr_data,
            green_enemy_palette,
        )
        canvas.alpha_composite(mouth_image, (0, 32 - mouth_image.height))
        canvas.alpha_composite(step_image, (16, 32 - step_image.height))
        return canvas

    for state, mouth in (
        ("Open", "bowser_mouth_opened"),
        ("Closed", "bowser_mouth_closed"),
    ):
        first = bowser_frame(mouth, "bowser_step_right")
        second = bowser_frame(mouth, "bowser_step_left")
        images[f"Bowser{state}1Right"] = first
        images[f"Bowser{state}1Left"] = flipped(first)
        images[f"Bowser{state}2Right"] = second
        images[f"Bowser{state}2Left"] = flipped(second)

    def atlas_sprite(
        x: int,
        y: int,
        width: int,
        height: int,
        palette_id: int,
    ) -> Image.Image:
        indexed = indexed_atlas.crop((x, y, x + width, y + height))
        return pad_sprite(
            colorize_indexed(indexed, palette_id, palette_records, nes_palette)
        )

    images["Mushroom"] = atlas_sprite(288, 96, 16, 16, 27)
    images["FireFlower1"] = atlas_sprite(160, 96, 16, 16, 24)
    images["FireFlower2"] = atlas_sprite(160, 96, 16, 16, 27)
    images["Star1"] = atlas_sprite(320, 96, 16, 16, 27)
    images["Star2"] = atlas_sprite(320, 96, 16, 16, 24)
    images["OneUp"] = atlas_sprite(288, 96, 16, 16, 24)
    images["Coin1"] = atlas_sprite(240, 80, 16, 16, 8)
    images["Coin2"] = atlas_sprite(256, 80, 16, 16, 8)
    images["Coin3"] = images["Coin1"].copy()
    # Godot's brick_piece_atlas.tres references this exact 8x8 CHR region.
    images["BrickPiece"] = atlas_sprite(160, 48, 8, 8, 0)
    images["Vine"] = atlas_sprite(160, 112, 8, 8, 24)
    images["Hammer"] = atlas_sprite(160, 64, 8, 16, 0)
    images["Fireball1"] = atlas_sprite(336, 112, 8, 8, 27)
    images["Fireball2"] = atlas_sprite(352, 112, 8, 8, 27)
    images["GoalFlag"] = atlas_sprite(16, 128, 16, 16, 24)
    images["CastleFlag"] = atlas_sprite(336, 96, 16, 16, 27)
    images["Firework1"] = atlas_sprite(320, 112, 16, 16, 27)
    images["Firework2"] = atlas_sprite(304, 112, 16, 16, 27)
    images["Firework3"] = atlas_sprite(288, 112, 16, 16, 27)
    images["Score100"] = atlas_sprite(384, 80, 12, 8, 24)
    images["Score400"] = atlas_sprite(384, 96, 12, 8, 24)
    images["Score800"] = atlas_sprite(384, 112, 12, 8, 24)
    images["Score2000"] = atlas_sprite(396, 88, 24, 8, 24)
    images["Score5000"] = atlas_sprite(396, 104, 24, 8, 24)
    platform = colorize_indexed(
        indexed_atlas.crop((344, 80, 376, 88)),
        27,
        palette_records,
        nes_palette,
    )
    images["Platform"] = pad_sprite(platform, x=0)

    missing = sorted(set(SPRITE_KEYS) - images.keys())
    extra = sorted(images.keys() - set(SPRITE_KEYS))
    if missing or extra:
        raise RuntimeError(f"Sprite contract mismatch: missing={missing}, extra={extra}")

    result: dict[str, str] = {}
    for key in SPRITE_KEYS:
        relative = pathlib.Path("generated") / "sprites" / f"{key}.png"
        save_png(images[key], output / relative)
        result[key] = relative.as_posix()
    return result


def export_semantic_tiles(
    output: pathlib.Path,
    indexed_atlas: Image.Image,
    palette_records: dict[int, list[int]],
    nes_palette: list[tuple[int, int, int]],
) -> dict[str, str]:
    result: dict[str, str] = {}
    for key, spec in SEMANTIC_TILE_SPECS.items():
        if spec is None:
            image = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
        else:
            x, y, width, height, palette_id = spec
            image = colorize_indexed(
                indexed_atlas.crop((x, y, x + width, y + height)),
                palette_id,
                palette_records,
                nes_palette,
            )
        relative = pathlib.Path("generated") / "tiles" / f"{key}.png"
        save_png(image, output / relative)
        result[key] = relative.as_posix()
    return result


def export_backgrounds(output: pathlib.Path) -> dict[str, str]:
    backgrounds: dict[str, str] = {}
    for theme in THEMES:
        image = Image.new("RGBA", (256, 240), THEME_CLEAR[theme])
        relative = pathlib.Path("generated") / "backgrounds" / f"{theme}.png"
        save_png(image, output / relative)
        backgrounds[theme] = relative.as_posix()
    return backgrounds


def glyph_grid(character: str) -> tuple[int, int]:
    if "0" <= character <= "9":
        return ord(character) - ord("0"), 0
    if "A" <= character <= "J":
        return ord(character) - ord("A"), 1
    if "K" <= character <= "T":
        return ord(character) - ord("K"), 2
    if "U" <= character <= "Z":
        return ord(character) - ord("U"), 3
    symbols = {"-": (0, 4), "*": (1, 4), "!": (2, 4), ".": (3, 4)}
    if character not in symbols:
        raise ValueError(f"Unsupported ROM HUD glyph: {character!r}")
    return symbols[character]


def export_hud(
    output: pathlib.Path,
    indexed_atlas: Image.Image,
    nes_palette: list[tuple[int, int, int]],
) -> dict[str, Any]:
    def glyph(character: str) -> Image.Image:
        column, row = glyph_grid(character)
        x = 160 + column * 8
        y = 144 + row * 8
        return colorize_monochrome(
            indexed_atlas.crop((x, y, x + 8, y + 8)),
            nes_palette[HUD_WHITE_NES_INDEX],
        )

    static = Image.new("RGBA", (256, 240), (0, 0, 0, 0))

    def draw_text(
        target: Image.Image,
        text: str,
        x: int,
        y: int,
    ) -> None:
        for index, character in enumerate(text):
            if character != " ":
                target.alpha_composite(
                    glyph(character),
                    (x + index * 8, y),
                )

    draw_text(static, "MARIO", 24, 8)
    draw_text(static, "*", 96, 16)
    draw_text(static, "WORLD", 144, 8)
    draw_text(static, "-", 160, 16)
    draw_text(static, "TIME", 200, 8)

    static_relative = pathlib.Path("generated") / "hud" / "static.png"
    save_png(static, output / static_relative)

    digits: dict[str, str] = {}
    for digit in range(10):
        relative = pathlib.Path("generated") / "hud" / f"digit_{digit}.png"
        save_png(glyph(str(digit)), output / relative)
        digits[str(digit)] = relative.as_posix()

    course_clear = Image.new("RGBA", (256, 240), (0, 0, 0, 255))
    draw_text(course_clear, "COURSE CLEAR!", 76, 56)
    draw_text(course_clear, "STAGE COMPLETE", 76, 80)
    draw_text(course_clear, "TIME BONUS", 88, 112)
    draw_text(course_clear, "FINAL SCORE", 84, 152)
    draw_text(course_clear, "CONTINUING...", 76, 200)
    course_clear_relative = (
        pathlib.Path("generated") / "hud" / "course_clear.png"
    )
    save_png(course_clear, output / course_clear_relative)

    world_clear = Image.new("RGBA", (256, 240), (0, 0, 0, 255))
    draw_text(world_clear, "WORLD CLEAR!", 80, 64)
    draw_text(world_clear, "THANK YOU MARIO!", 64, 104)
    draw_text(world_clear, "YOUR QUEST CONTINUES", 40, 152)
    world_clear_relative = (
        pathlib.Path("generated") / "hud" / "world_clear.png"
    )
    save_png(world_clear, output / world_clear_relative)

    game_complete = Image.new("RGBA", (256, 240), (0, 0, 0, 255))
    draw_text(game_complete, "THANK YOU MARIO!", 64, 56)
    draw_text(game_complete, "YOUR QUEST IS OVER", 56, 104)
    draw_text(game_complete, "THE END", 100, 176)
    game_complete_relative = (
        pathlib.Path("generated") / "hud" / "game_complete.png"
    )
    save_png(game_complete, output / game_complete_relative)
    return {
        "static": static_relative.as_posix(),
        "digits": digits,
        "courseClear": course_clear_relative.as_posix(),
        "worldClear": world_clear_relative.as_posix(),
        "gameComplete": game_complete_relative.as_posix(),
    }


def export_level_sources(
    output: pathlib.Path,
    levels: list[dict[str, Any]],
) -> dict[str, str]:
    result: dict[str, str] = {}
    for level in levels:
        level_id = level["_id"]
        relative = pathlib.Path("generated") / "levels" / f"{level_id}.json"
        copied = {key: value for key, value in level.items() if not key.startswith("_")}
        relative_path = output / relative
        relative_path.parent.mkdir(parents=True, exist_ok=True)
        relative_path.write_text(
            json.dumps(copied, ensure_ascii=False, separators=(",", ":")),
            encoding="utf-8",
        )
        result[level_id] = relative.as_posix()
    return result


def expand_runtime_entities(level: dict[str, Any]) -> list[dict[str, Any]]:
    """Expand reference stream/group entities into deterministic runtime actors."""

    simple_types = {
        "goomba": "goomba",
        "koopa_green": "koopa_green",
        "koopa_red": "koopa_red",
        "koopa_para_jump_green": "paratroopa_jump_green",
        "koopa_para_jump_red": "paratroopa_jump_red",
        "koopa_para_fly_green": "paratroopa_fly_green",
        "koopa_para_fly_red": "paratroopa_fly_red",
        "buzzy_beetle": "buzzy_beetle",
        "blooper": "blooper",
        "cheep_red": "cheep_red",
        "cheep_grey": "cheep_grey",
        "cheep_fly": "cheep_fly",
        "hammer_bro": "hammer_bro",
        "lakitu": "lakitu",
        "piranha_plant": "piranha_plant",
        "spiny": "spiny",
        "podoboo": "podoboo",
        "bowser": "bowser",
        "bowser_flame": "bowser_flame",
        "bullet": "bullet",
        "spring": "spring",
        "toad": "toad",
        "princess": "princess",
        "plat_std_h": "platform_horizontal",
        "plat_std_h_b": "platform_horizontal_phase",
        "plat_std_v": "platform_vertical",
        "plat_l_up": "platform_lift_up",
        "plat_s_up": "platform_lift_up",
        "plat_l_down": "platform_lift_down",
        "plat_s_down": "platform_lift_down",
        "plat_drop": "platform_drop",
        "plat_bal": "platform_balance",
        "firebar_clock_slow": "firebar_clockwise",
        "firebar_clock_fast": "firebar_clockwise_fast",
        "firebar_counter_slow": "firebar_counter",
        "firebar_long": "firebar_long",
        "bullet_cheep_swarm": "cheep_fly",
    }
    group_types = {
        "goomba_duo_lo": ("goomba", 2, False),
        "goomba_trio_lo": ("goomba", 3, False),
        "goomba_duo_hi": ("goomba", 2, True),
        "goomba_trio_hi": ("goomba", 3, True),
        "koopa_duo_lo": ("koopa_green", 2, False),
        "koopa_trio_lo": ("koopa_green", 3, False),
        "koopa_duo_hi": ("koopa_green", 2, True),
        "koopa_trio_hi": ("koopa_green", 3, True),
    }
    actor_heights = {
        "koopa_green": 24,
        "koopa_red": 24,
        "paratroopa_jump_green": 24,
        "paratroopa_jump_red": 24,
        "paratroopa_fly_green": 24,
        "paratroopa_fly_red": 24,
        "blooper": 24,
        "hammer_bro": 24,
        "lakitu": 24,
        "piranha_plant": 24,
        "bowser": 32,
        "spring": 24,
        "toad": 24,
        "princess": 24,
    }

    actors: list[dict[str, Any]] = []
    for entity in level.get("entities", []):
        entity_type = str(entity.get("type", "")).strip().lower()
        if entity_type in group_types:
            kind, count, group_is_high = group_types[entity_type]
        elif entity_type in simple_types:
            kind, count = simple_types[entity_type], 1
            group_is_high = None
        else:
            # Warp markers are exported separately by the reference level
            # scenes and are not hostile/rendered actors.
            continue
        if kind == "toad" and str(level.get("_id", "")) == "8-4":
            kind = "princess"
        actor_height = actor_heights.get(kind, 16)

        for offset in range(count):
            if group_is_high is not None:
                # HandleGroupEnemies advances each actor by $18 (24 px),
                # and selects the $70/$b0 vertical band from the group id.
                actors.append(
                    {
                        "type": kind,
                        "xPixels": (int(entity["col"]) + 16) * 16
                        + offset * 24,
                        "yPixels": 13 * 16
                        - actor_height
                        - (64 if group_is_high else 0),
                    }
                )
                continue
            actors.append(
                {
                    "type": kind,
                    # Enemy data is decoded relative to the off-screen page
                    # following the initial viewport. The Godot scene builder
                    # omits this page bias; the original stream parser does not.
                    "xPixels": (int(entity["col"]) + 16 + offset) * 16,
                    # The stream row is an actor baseline. Runtime rows add the
                    # two NES HUD rows, then subtract the real actor height.
                    "yPixels": (int(entity["row"]) + 2) * 16
                    - actor_height,
                }
            )
    for row, metatile_row in enumerate(level.get("grid", [])):
        for column, metatile in enumerate(metatile_row):
            if int(metatile) == 103:
                actors.append(
                    {
                        "type": "spring",
                        "x": column,
                        # Runtime rows include the two NES HUD rows.
                        "y": row + 2,
                    }
                )
            elif int(metatile) == 100:
                actors.append(
                    {
                        "type": "bullet",
                        "x": column,
                        "y": row + 2,
                    }
                )
    return actors


def runtime_goal(level: dict[str, Any]) -> tuple[int, str]:
    width = int(level["cols"])
    grid = level["grid"]
    for target, goal_kind in ((197, "castle_axe"), (36, "flagpole")):
        for row in grid:
            for column, metatile in enumerate(row):
                if int(metatile) == target:
                    return column, goal_kind

    # Underground and underwater main areas hand off to the attached exterior
    # segment through a route. Keep an area-exit sentinel behind that route so
    # the runtime never treats the interior as a flagpole course.
    return max(1, width - 16), "area_exit"


# These routes are decoded from ProcessEnemyData's three-byte area-pointer
# commands in the original 6502 program.  The Godot checkout supplies only the
# already-expanded tile grids; it is deliberately not the authority for route
# destinations, return pages, or warp-zone world numbers.
COURSE_START_AREAS = {
    "1-2": "misc-underground-transition",
    "2-2": "misc-underground-transition",
    "4-2": "misc-underground-transition",
    "7-2": "misc-underground-transition",
}


COURSE_WARPS: dict[str, list[dict[str, Any]]] = {
    "1-1": [{"kind": "down_pipe", "x": 57, "destination": "bonus-a", "returnX": 2}],
    "1-2": [
        {"kind": "down_pipe", "x": 103, "destination": "bonus-b", "returnX": 34},
        {"kind": "side_pipe", "x": 166, "destination": "misc-underground-end"},
        {"kind": "world", "x": 178, "world": 4},
        {"kind": "world", "x": 182, "world": 3},
        {"kind": "world", "x": 186, "world": 2},
    ],
    "2-1": [
        {"kind": "vine", "x": 83, "destination": "bonus-h", "returnX": 2},
        {"kind": "down_pipe", "x": 103, "destination": "bonus-a", "returnX": 2},
    ],
    "2-2": [{"kind": "side_pipe", "x": 189, "destination": "misc-underground-end"}],
    "3-1": [
        {"kind": "down_pipe", "x": 38, "destination": "bonus-c", "returnX": 66},
        {"kind": "vine", "x": 131, "destination": "bonus-i", "returnX": 2},
    ],
    "4-1": [{"kind": "down_pipe", "x": 132, "destination": "bonus-d", "returnX": 98}],
    "4-2": [
        {"kind": "vine", "x": 64, "destination": "bonus-j"},
        {"kind": "down_pipe", "x": 84, "destination": "bonus-e", "returnX": 130},
        {"kind": "side_pipe", "x": 187, "destination": "misc-underground-end"},
        {"kind": "world", "x": 214, "world": 5},
    ],
    "5-1": [{"kind": "down_pipe", "x": 156, "destination": "bonus-e", "returnX": 130}],
    "5-2": [
        {"kind": "down_pipe", "x": 55, "destination": "bonus-f", "returnX": 2},
        {"kind": "vine", "x": 85, "destination": "bonus-h", "returnX": 2},
    ],
    "6-2": [
        {"kind": "down_pipe", "x": 19, "destination": "bonus-e", "returnX": 130},
        {"kind": "down_pipe", "x": 56, "destination": "bonus-f", "returnX": 2},
        {"kind": "vine", "x": 81, "destination": "bonus-k", "returnX": 2},
        {"kind": "down_pipe", "x": 153, "destination": "bonus-d", "returnX": 98},
    ],
    "7-1": [{"kind": "down_pipe", "x": 93, "destination": "bonus-a", "returnX": 2}],
    "7-2": [{"kind": "side_pipe", "x": 189, "destination": "misc-underground-end"}],
    "8-1": [{"kind": "down_pipe", "x": 104, "destination": "bonus-b", "returnX": 34}],
    "8-2": [{"kind": "down_pipe", "x": 156, "destination": "bonus-e", "returnX": 130}],
    "8-4": [
        {"kind": "down_pipe", "x": 51, "destination": "8-4", "destinationX": 18},
        {"kind": "down_pipe", "x": 81, "destination": "8-4", "destinationX": 114},
        {"kind": "down_pipe", "x": 132, "destination": "8-4", "destinationX": 18},
        {"kind": "down_pipe", "x": 152, "destination": "8-4", "destinationX": 194},
        {"kind": "down_pipe", "x": 212, "destination": "8-4", "destinationX": 18},
        {"kind": "down_pipe", "x": 228, "destination": "bonus-g", "returnX": 258},
        {"kind": "down_pipe", "x": 266, "destination": "8-4", "destinationX": 18},
    ],
}


AREA_WARPS: dict[str, list[dict[str, Any]]] = {
    "misc-underground-transition": [
        {"kind": "down_pipe", "x": 12, "destination": "$course"}
    ],
    "bonus-a": [{"kind": "side_pipe", "x": 13, "destination": "$return"}],
    "bonus-b": [{"kind": "side_pipe", "x": 13, "destination": "$return"}],
    "bonus-c": [{"kind": "side_pipe", "x": 13, "destination": "$return"}],
    "bonus-d": [{"kind": "side_pipe", "x": 13, "destination": "$return"}],
    "bonus-e": [{"kind": "side_pipe", "x": 13, "destination": "$return"}],
    "bonus-f": [{"kind": "auto", "x": 75, "destination": "$return"}],
    "bonus-g": [{"kind": "auto", "x": 81, "destination": "$return"}],
    "bonus-h": [{"kind": "auto", "x": 84, "destination": "$return"}],
    "bonus-i": [{"kind": "auto", "x": 100, "destination": "$return"}],
    "bonus-j": [
        {"kind": "world", "x": 50, "world": 8},
        {"kind": "world", "x": 54, "world": 7},
        {"kind": "world", "x": 58, "world": 6},
    ],
    "bonus-k": [{"kind": "auto", "x": 100, "destination": "$return"}],
}


def runtime_pipe_top(level: dict[str, Any], x: int) -> int:
    """Return the runtime row of an enterable 16/17 vertical pipe cap."""

    grid = level["grid"]
    for row_index, row in enumerate(grid):
        if x + 1 < len(row) and int(row[x]) == 16 and int(row[x + 1]) == 17:
            return row_index + 2
    # Warp-zone pipes can use scenery variants after the first column.  The
    # runtime still validates X/grounding, and -1 intentionally skips Y gating.
    return -1


def runtime_side_pipe_row(level: dict[str, Any], x: int) -> int:
    """Return the runtime row of a right-facing pipe opening."""

    grid = level["grid"]
    for row_index, row in enumerate(grid):
        if x < len(row) and int(row[x]) in {28, 107}:
            return row_index + 2
    return -1


def runtime_warps(level: dict[str, Any], routes: list[dict[str, Any]]) -> list[dict[str, Any]]:
    result: list[dict[str, Any]] = []
    for source in routes:
        route = dict(source)
        if route["kind"] in {"down_pipe", "world"}:
            route["y"] = runtime_pipe_top(level, int(route["x"]))
        elif route["kind"] == "side_pipe":
            route["y"] = runtime_side_pipe_row(level, int(route["x"]))
        route.setdefault("destinationX", 2)
        route.setdefault("destinationY", 12)
        route.setdefault("returnY", 12)
        result.append(route)
    return result


def runtime_level(level: dict[str, Any], *, formal_course: bool) -> dict[str, Any]:
    width = int(level["cols"])
    empty_hud_row = [0] * width
    metatile_rows = [
        empty_hud_row.copy(),
        empty_hud_row.copy(),
        *[[int(value) for value in row] for row in level["grid"]],
    ]
    goal_x, goal_kind = runtime_goal(level)
    level_id = str(level["_id"])
    routes = COURSE_WARPS.get(level_id, []) if formal_course else AREA_WARPS.get(level_id, [])
    return {
        "id": level_id,
        "name": f"WORLD {level_id}" if formal_course else level_id.replace("-", " ").upper(),
        "theme": str(level["area_type_name"]).lower(),
        "spawnX": 2,
        "spawnY": 12,
        "goalX": goal_x,
        "goalKind": goal_kind,
        "timeLimitSeconds": 400,
        "startArea": COURSE_START_AREAS.get(level_id) if formal_course else None,
        "metatileRows": metatile_rows,
        "enemies": expand_runtime_entities(level),
        "warps": runtime_warps(level, routes),
    }


def export_runtime_campaign(
    levels: list[dict[str, Any]],
    path: pathlib.Path,
) -> dict[str, Any]:
    """Convert all 32 reference main courses into the private runtime schema."""

    runtime_levels: list[dict[str, Any]] = []
    main_levels = [
        level
        for level in levels
        if re.fullmatch(r"[1-8]-[1-4]", str(level["_id"]))
    ]
    main_levels.sort(
        key=lambda level: tuple(
            int(part) for part in str(level["_id"]).split("-")
        )
    )
    for level in main_levels:
        runtime_levels.append(runtime_level(level, formal_course=True))

    if len(runtime_levels) != 32:
        raise RuntimeError(
            f"Expected 32 main courses, exported {len(runtime_levels)}."
        )

    auxiliary_levels = [
        level
        for level in levels
        if not re.fullmatch(r"[1-8]-[1-4]", str(level["_id"]))
    ]
    runtime_areas = [
        runtime_level(level, formal_course=False)
        for level in auxiliary_levels
    ]
    if len(runtime_areas) != 13:
        raise RuntimeError(
            f"Expected 13 auxiliary areas, exported {len(runtime_areas)}."
        )

    campaign = {
        "schemaVersion": 1,
        "assetSource": "private-local-rom-extraction",
        "notice": (
            "Generated locally from the user's ROM. "
            "Do not commit, publish, package, or redistribute."
        ),
        "levels": runtime_levels,
        "areas": runtime_areas,
    }
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        json.dumps(campaign, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    return campaign


def build_level_preview(
    output: pathlib.Path,
    level: dict[str, Any],
    metatile_files: dict[str, str],
    *,
    width_tiles: int = 16,
    file_name: str = "1-1-start.png",
) -> pathlib.Path:
    image = Image.new(
        "RGBA",
        (width_tiles * 16, 240),
        THEME_CLEAR["overworld"],
    )
    theme = str(level["area_type_name"]).lower()
    for row_index, row in enumerate(level["grid"]):
        for column in range(min(width_tiles, len(row))):
            metatile_id = int(row[column])
            relative = metatile_files.get(f"{theme}:{metatile_id}")
            if relative is None:
                continue
            tile = Image.open(output / relative).convert("RGBA")
            image.alpha_composite(tile, (column * 16, 32 + row_index * 16))
    preview = output / "generated" / "previews" / file_name
    save_png(image, preview)
    return preview


def build_asset_sheet(
    output: pathlib.Path,
    tile_files: dict[str, str],
    sprite_files: dict[str, str],
) -> pathlib.Path:
    sheet = Image.new("RGBA", (512, 224), (28, 28, 32, 255))
    draw = ImageDraw.Draw(sheet)
    for index, key in enumerate(tile_files):
        tile = Image.open(output / tile_files[key]).convert("RGBA")
        x = 8 + index * 24
        sheet.alpha_composite(tile, (x, 8))
    for index, key in enumerate(sprite_files):
        sprite = Image.open(output / sprite_files[key]).convert("RGBA")
        x = 8 + (index % 14) * 36
        y = 48 + (index // 14) * 40
        sheet.alpha_composite(sprite, (x, y))
    draw.text((8, 208), "Private ROM extraction preview", fill=(230, 230, 230, 255))
    preview = output / "generated" / "previews" / "asset-sheet.png"
    save_png(sheet, preview)
    return preview


def main() -> int:
    args = parse_args()
    rom = args.rom.resolve()
    reference = args.reference.resolve()
    output = args.output.resolve()
    campaign_path = args.campaign.resolve()

    if not rom.is_file():
        raise FileNotFoundError(f"Private ROM not found: {rom}")
    if not reference.is_dir():
        raise FileNotFoundError(f"Reference checkout not found: {reference}")

    rom_info = validate_rom(rom)
    reference_commit = get_reference_commit(reference)
    if (
        reference_commit != REFERENCE_COMMIT
        and not args.allow_reference_version_mismatch
    ):
        raise RuntimeError(
            "Reference checkout version mismatch: "
            f"expected {REFERENCE_COMMIT}, got {reference_commit}."
        )

    generator_root = reference / "_gen_assets"
    script_root = generator_root / "scripts"
    sys.path.insert(0, str(script_root))
    extractor = import_reference_module(
        script_root / "smb_sprite_extractor.py", "smb_reference_extractor"
    )
    sprite_data = import_reference_module(
        script_root / "smb_sprite_data.py", "smb_reference_sprite_data"
    )
    main_module = import_reference_module(
        generator_root / "main.py", "smb_reference_main"
    )

    chr_data = extractor.load_chr_rom(rom)
    indexed_atlas = main_module.build_chr_mapping(chr_data)
    indexed_relative = pathlib.Path("generated") / "reference" / "chr-mapping-indexed.png"
    save_png(indexed_atlas, output / indexed_relative)

    palette_records = load_palette_records(generator_root / "data" / "palettes.json")
    direct_map = parse_metatile_map(reference / "scripts" / "level_builder.gd")
    levels = load_level_sources(reference)
    if not levels:
        raise RuntimeError("Reference checkout contains no level JSON sources.")

    backgrounds = export_backgrounds(output)
    hud = export_hud(
        output,
        indexed_atlas,
        extractor.NES_PALETTE,
    )
    tiles = export_semantic_tiles(
        output,
        indexed_atlas,
        palette_records,
        extractor.NES_PALETTE,
    )
    sprites = export_sprites(
        output,
        chr_data,
        indexed_atlas,
        palette_records,
        extractor,
        sprite_data,
        extractor.NES_PALETTE,
    )
    metatiles, unresolved = export_metatiles(
        output,
        levels,
        chr_data,
        extractor,
        indexed_atlas,
        direct_map,
        palette_records,
        extractor.NES_PALETTE,
    )
    first_level = next(level for level in levels if level["_id"] == "1-1")
    first_theme = str(first_level["area_type_name"]).lower()
    first_level_keys = {
        f"{first_theme}:{int(value)}"
        for row in first_level["grid"]
        for value in row
    }
    unresolved_first_level = sorted(first_level_keys.intersection(unresolved))
    if unresolved_first_level:
        raise RuntimeError(
            "WORLD 1-1 contains unresolved metatiles: "
            + ", ".join(unresolved_first_level)
        )
    level_files = export_level_sources(output, levels)

    runtime_campaign = export_runtime_campaign(levels, campaign_path)
    level_preview = build_level_preview(output, first_level, metatiles)
    full_level_preview = build_level_preview(
        output,
        first_level,
        metatiles,
        width_tiles=max(len(row) for row in first_level["grid"]),
        file_name="1-1-full.png",
    )
    sheet_preview = build_asset_sheet(output, tiles, sprites)

    source_manifest = {
        "$schema": "../smb_asset_source.schema.json",
        "schemaVersion": 1,
        "packId": f"smb-private-{rom_info['sha256'][:12].lower()}",
        "background": backgrounds["overworld"],
        "backgrounds": backgrounds,
        "tiles": tiles,
        "sprites": sprites,
        "hud": hud,
        "metatiles": metatiles,
        "levels": level_files,
        "sounds": {},
        "attribution": (
            "Locally extracted from the user's ROM with "
            "aydenspringer/super-mario-bros-in-godot; do not redistribute."
        ),
    }
    (output / "source_manifest.json").write_text(
        json.dumps(source_manifest, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )

    report = {
        "schemaVersion": 1,
        "rom": rom_info,
        "reference": {
            "repository": "https://github.com/aydenspringer/super-mario-bros-in-godot",
            "commit": reference_commit,
        },
        "counts": {
            "semanticTiles": len(tiles),
            "sprites": len(sprites),
            "metatiles": len(metatiles),
            "levels": len(level_files),
            "runtimeCampaignLevels": len(runtime_campaign["levels"]),
        },
        "unresolvedMetatiles": unresolved,
        "previews": [
            level_preview.relative_to(output).as_posix(),
            full_level_preview.relative_to(output).as_posix(),
            sheet_preview.relative_to(output).as_posix(),
        ],
        "distribution": "private-local-only",
    }
    (output / "extraction_report.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )

    print(
        "Extracted private SMB pack "
        f"{source_manifest['packId']}: {len(tiles)} semantic tiles, "
        f"{len(sprites)} sprites, {len(metatiles)} themed metatiles, "
        f"{len(level_files)} level sources."
    )
    if unresolved:
        print(
            f"Warning: {len(unresolved)} scene-backed metatile variants are "
            "transparent; see extraction_report.json."
        )
    print(f"Preview: {level_preview}")
    print(f"Preview: {full_level_preview}")
    print(f"Preview: {sheet_preview}")
    print(f"Private runtime campaign: {campaign_path}")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as error:
        print(f"ERROR: {error}", file=sys.stderr)
        raise SystemExit(1) from error
