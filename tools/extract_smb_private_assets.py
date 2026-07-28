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

SEMANTIC_TILE_SPECS = {
    "Empty": None,
    "Ground": (0, 0, 16, 16, 4),
    "Brick": (32, 0, 16, 16, 4),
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
    "Mushroom",
    "FireFlower1",
    "FireFlower2",
    "Star1",
    "Star2",
    "OneUp",
    "Coin1",
    "Coin2",
    "Coin3",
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
        if path.stem.startswith(("bonus_", "misc-")) or re.fullmatch(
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

    # A transparent frame is safer than substituting unrelated artwork.  The
    # unresolved ID remains listed in extraction_report.json for follow-up.
    return Image.new("RGBA", (16, 16), (0, 0, 0, 0))


def export_metatiles(
    output: pathlib.Path,
    levels: list[dict[str, Any]],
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
                indexed_atlas,
                direct_map,
                palette_records,
                nes_palette,
            )
            if (
                metatile_id != 0
                and metatile_id not in direct_map
                and metatile_id not in SCENE_METATILES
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


def export_background(output: pathlib.Path) -> str:
    image = Image.new("RGBA", (256, 240), THEME_CLEAR["overworld"])
    relative = pathlib.Path("generated") / "background.png"
    save_png(image, output / relative)
    return relative.as_posix()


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
    palette_records: dict[int, list[int]],
    nes_palette: list[tuple[int, int, int]],
) -> dict[str, Any]:
    def glyph(character: str) -> Image.Image:
        column, row = glyph_grid(character)
        x = 160 + column * 8
        y = 144 + row * 8
        return colorize_indexed(
            indexed_atlas.crop((x, y, x + 8, y + 8)),
            4,
            palette_records,
            nes_palette,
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
    draw_text(course_clear, "WORLD 1-1", 92, 80)
    draw_text(course_clear, "TIME BONUS", 88, 112)
    draw_text(course_clear, "FINAL SCORE", 84, 152)
    draw_text(course_clear, "R TO REPLAY", 84, 200)
    course_clear_relative = (
        pathlib.Path("generated") / "hud" / "course_clear.png"
    )
    save_png(course_clear, output / course_clear_relative)
    return {
        "static": static_relative.as_posix(),
        "digits": digits,
        "courseClear": course_clear_relative.as_posix(),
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


def export_runtime_campaign(
    level: dict[str, Any],
    path: pathlib.Path,
) -> dict[str, Any]:
    """Convert the reference 1-1 grid into the private runtime schema."""

    width = int(level["cols"])
    empty_hud_row = [0] * width
    metatile_rows = [
        empty_hud_row.copy(),
        empty_hud_row.copy(),
        *[[int(value) for value in row] for row in level["grid"]],
    ]

    enemies: list[dict[str, Any]] = []
    for entity in level.get("entities", []):
        entity_type = str(entity.get("type", ""))
        if entity_type == "goomba":
            kind, count = "goomba", 1
        elif entity_type == "goomba_duo_lo":
            kind, count = "goomba", 2
        elif entity_type == "koopa_green":
            kind, count = "koopa", 1
        else:
            continue

        for offset in range(count):
            enemies.append(
                {
                    "type": kind,
                    # SMB's enemy stream is positioned one 256 px screen
                    # after the area-object coordinate origin. The reference
                    # extractor exposes the raw enemy column, so restore that
                    # initial 16-metatile page here.
                    "x": int(entity["col"]) + 16 + offset,
                    # The reference places a 16px actor at row*16 - 16.
                    # Two HUD rows shift that top-left coordinate to row + 1.
                    "y": int(entity["row"]) + 1,
                }
            )

    goal_x = next(
        (
            column
            for row in level["grid"]
            for column, metatile in enumerate(row)
            if int(metatile) == 36
        ),
        width - 25,
    )
    campaign = {
        "schemaVersion": 1,
        "assetSource": "private-local-rom-extraction",
        "notice": (
            "Generated locally from the user's ROM. "
            "Do not commit, publish, package, or redistribute."
        ),
        "levels": [
            {
                "id": "1-1",
                "name": "WORLD 1-1",
                "theme": str(level["area_type_name"]).lower(),
                "spawnX": 2,
                "spawnY": 12,
                "goalX": goal_x,
                "timeLimitSeconds": 400,
                "metatileRows": metatile_rows,
                "enemies": enemies,
            }
        ],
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

    background = export_background(output)
    hud = export_hud(
        output,
        indexed_atlas,
        palette_records,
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

    runtime_campaign = export_runtime_campaign(first_level, campaign_path)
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
        "background": background,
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
