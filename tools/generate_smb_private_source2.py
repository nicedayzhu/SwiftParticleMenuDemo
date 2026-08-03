#!/usr/bin/env python3
"""Generate private Source 2 authoring resources from the extracted SMB pack."""

from __future__ import annotations

import argparse
import hashlib
import json
import pathlib
import re
import shutil
import sys
from typing import Any

from PIL import Image


CANVAS_WIDTH = 256
CANVAS_HEIGHT = 256
GAME_HEIGHT = 240
CANVAS_Y_OFFSET = (CANVAS_HEIGHT - GAME_HEIGHT) // 2
PIXEL_SCALE = 4
# Tile cards are displayed at the same world-overlay size regardless of their
# source texture resolution. A 2x nearest-neighbour carrier keeps every NES
# pixel aligned to the 4x 1080p output grid while preventing large MKS atlases
# from crossing Source 2's 128 KiB non-streaming texture payload limit.
TILE_TEXTURE_PIXEL_SCALE = 2
TILE_SIZE_PIXELS = 16
# ResourceCompiler stores per-sequence metadata in the non-streaming payload.
# Its 128 KiB ceiling is reached before MKS's absolute 1024-sequence limit, so
# leave enough headroom for the texture header and future compiler variation.
MAX_TILE_ATLAS_SEQUENCES = 920
TILE_RESOURCE_REVISION = "r2"
ACTOR_SIZE_PIXELS = 32
HUD_DIGIT_SIZE_PIXELS = 8
VIEWPORT_TILE_COLUMNS = 16
# The seventeenth column is an entering right-edge buffer for pixel scrolling.
TILE_COLUMNS = VIEWPORT_TILE_COLUMNS + 1
TILE_ROWS = 15
FIRST_TILE_ROW = 2
ACTOR_SLOTS = 48
TILE_GROUPS_PER_ROW = 2
TILES_PER_GROUP = (
    TILE_COLUMNS + TILE_GROUPS_PER_ROW - 1
) // TILE_GROUPS_PER_ROW
ACTORS_PER_GROUP = 4
ACTOR_GROUPS = ACTOR_SLOTS // ACTORS_PER_GROUP
BACKGROUND_DEPTH_SORT_BIAS = 10.0
TILE_DEPTH_SORT_BIAS = 6.0
ACTOR_DEPTH_SORT_BIAS = 3.0
HUD_DEPTH_SORT_BIAS = 0.0
SETTLEMENT_DEPTH_SORT_BIAS = -2.0
# At 1920x1080 this produces a 1024px carrier: every NES pixel is exactly 4px.
PIXEL_PERFECT_1080P_SIZE = 0.711111
TILE_OVERLAY_SIZE = PIXEL_PERFECT_1080P_SIZE / VIEWPORT_TILE_COLUMNS
ACTOR_OVERLAY_SIZE = PIXEL_PERFECT_1080P_SIZE / (
    CANVAS_WIDTH / ACTOR_SIZE_PIXELS
)
HUD_DIGIT_OVERLAY_SIZE = PIXEL_PERFECT_1080P_SIZE / (
    CANVAS_WIDTH / HUD_DIGIT_SIZE_PIXELS
)


def parse_args() -> argparse.Namespace:
    project_root = pathlib.Path(__file__).resolve().parent.parent
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--source",
        type=pathlib.Path,
        default=project_root / "smb_asset_source",
    )
    parser.add_argument(
        "--materials",
        type=pathlib.Path,
        default=project_root / "resources_src" / "materials" / "swift_particle_menu",
    )
    parser.add_argument(
        "--particles",
        type=pathlib.Path,
        default=project_root / "resources_src" / "particles" / "swift_particle_menu",
    )
    parser.add_argument(
        "--sounds",
        type=pathlib.Path,
        default=project_root / "resources_src" / "sounds" / "dagou" / "smb_private",
    )
    parser.add_argument(
        "--soundevents",
        type=pathlib.Path,
        default=(
            project_root
            / "resources_src"
            / "soundevents"
        ),
    )
    parser.add_argument(
        "--manifest",
        type=pathlib.Path,
        default=project_root / "smb_asset_manifest.local.json",
    )
    parser.add_argument(
        "--campaign",
        type=pathlib.Path,
        default=project_root / "smb_campaign.local.json",
    )
    return parser.parse_args()


def read_json(path: pathlib.Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def write_text(path: pathlib.Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    normalized = content.replace("\r\n", "\n").rstrip() + "\n"
    if path.exists() and path.read_text(encoding="utf-8") == normalized:
        return
    path.write_text(normalized, encoding="utf-8", newline="\n")


def save_png(path: pathlib.Path, image: Image.Image) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path, format="PNG", optimize=True)


def load_asset(source: pathlib.Path, relative: str) -> Image.Image:
    path = (source / relative).resolve()
    source_root = source.resolve()
    if source_root not in path.parents:
        raise ValueError(f"Asset path escapes source directory: {relative}")
    if not path.is_file():
        raise FileNotFoundError(path)
    return Image.open(path).convert("RGBA")


def generate_sounds(
    source: pathlib.Path,
    output: pathlib.Path,
    source_manifest: dict[str, Any],
) -> tuple[dict[str, str], dict[str, dict[str, Any]]]:
    output.mkdir(parents=True, exist_ok=True)
    for stale in output.iterdir():
        if stale.is_file():
            stale.unlink()

    source_root = source.resolve()
    event_sounds: dict[str, str] = {}
    used_names: set[str] = set()
    for event_name, relative in source_manifest.get("sounds", {}).items():
        if not re.fullmatch(r"[A-Za-z][A-Za-z0-9]*", event_name):
            raise ValueError(f"Invalid SMB sound event key: {event_name}")
        source_path = (source / str(relative)).resolve()
        if source_root not in source_path.parents:
            raise ValueError(f"Sound path escapes source directory: {relative}")
        if source_path.suffix.lower() != ".wav" or not source_path.is_file():
            raise ValueError(f"SMB sound must be an existing WAV file: {relative}")

        destination_name = source_path.name.lower()
        if destination_name not in used_names:
            used_names.add(destination_name)
            shutil.copy2(source_path, output / destination_name)
        event_sounds[event_name] = (
            "sounds/dagou/smb_private/"
            f"{pathlib.Path(destination_name).stem}.vsnd"
        )

    music_tracks: dict[str, dict[str, Any]] = {}
    for track_name, track in source_manifest.get("music", {}).items():
        if not re.fullmatch(r"[A-Za-z][A-Za-z0-9]*", track_name):
            raise ValueError(f"Invalid SMB music track key: {track_name}")
        if not isinstance(track, dict):
            raise ValueError(f"SMB music track must be an object: {track_name}")
        relative = str(track.get("file", ""))
        source_path = (source / relative).resolve()
        if source_root not in source_path.parents:
            raise ValueError(f"Music path escapes source directory: {relative}")
        if source_path.suffix.lower() != ".mp3" or not source_path.is_file():
            raise ValueError(
                f"SMB music must be an existing MP3 file: {relative}"
            )
        duration_seconds = float(track.get("durationSeconds", 0))
        if duration_seconds <= 0:
            raise ValueError(
                f"SMB music duration must be positive: {track_name}"
            )

        destination_name = source_path.name.lower()
        if destination_name in used_names:
            raise ValueError(f"Duplicate SMB sound output name: {destination_name}")
        used_names.add(destination_name)
        shutil.copy2(source_path, output / destination_name)
        music_tracks[track_name] = {
            "path": (
                "sounds/dagou/smb_private/"
                f"{pathlib.Path(destination_name).stem}.vsnd"
            ),
            "event": f"SwiftParticleMenu.SMB.Music.{track_name}",
            "durationSeconds": duration_seconds,
            "loop": bool(track.get("loop", False)),
        }
    return event_sounds, music_tracks


def generate_music_soundevents(
    output: pathlib.Path,
    music_tracks: dict[str, dict[str, Any]],
) -> pathlib.Path:
    output.mkdir(parents=True, exist_ok=True)
    legacy_event_paths = [
        output / "soundevents_addon.vsndevts",
        output / "swift_particle_menu" / "smb_private_music.vsndevts",
    ]
    for legacy_event_path in legacy_event_paths:
        if legacy_event_path.is_file():
            legacy_event_path.unlink()
    legacy_event_dir = legacy_event_paths[-1].parent
    if legacy_event_dir.is_dir() and not any(legacy_event_dir.iterdir()):
        legacy_event_dir.rmdir()

    # Use a unique root-level resource and explicitly precache it at map load.
    # This follows established CS2 sound plugins and prevents an unrelated
    # addon's generic soundevents_addon resource from shadowing our events.
    event_path = output / "soundevents_swift_particle_menu_smb.vsndevts"
    lines = [
        (
            "<!-- kv3 encoding:text:version"
            "{e21c7f3c-8a33-41c5-9977-a76d3a32aa0d} "
            "format:generic:version"
            "{7412167c-06e9-4698-aff2-e63eb59037e7} -->"
        ),
        "{",
        "\tSwiftParticleMenu.SMB.Base =",
        "\t{",
        # Match CS2's own recipient-local UI event stack. csgo_music is
        # semantically tempting here, but it is muted when the player's
        # music-volume setting is zero. SwiftlyS2 emits a source index of -1
        # at the recipient, so this non-attenuating csgo_mega definition
        # remains local, centered, and governed by normal game/UI volume.
        '\t\ttype = "csgo_mega"',
        "\t\tvolume = 1.0",
        "\t\tpitch = 1.0",
        '\t\tmixgroup = "UI"',
        "\t\tducking_bypass = 1.0",
        "\t\treverb_wet = 0.0",
        "\t\tvsnd_pause_with_game = false",
        "\t\tdistance_effect_mix = 0.0",
        "\t\tocclusion_frequency_scale = 0.0",
        "\t\tuse_distance_volume_mapping_curve = true",
        "\t\tuse_distance_unfiltered_stereo_mapping_curve = true",
        "\t\tdistance_volume_mapping_curve =",
        "\t\t[",
        "\t\t\t[",
        "\t\t\t\t0.0, 1.0, 0.0, 0.0,",
        "\t\t\t\t2.0, 3.0,",
        "\t\t\t],",
        "\t\t\t[",
        "\t\t\t\t300.0, 1.0, 0.0, 0.0,",
        "\t\t\t\t2.0, 3.0,",
        "\t\t\t],",
        "\t\t]",
        "\t\tdistance_unfiltered_stereo_mapping_curve =",
        "\t\t[",
        "\t\t\t[",
        "\t\t\t\t0.0, 1.0, 0.0, 0.0,",
        "\t\t\t\t2.0, 3.0,",
        "\t\t\t],",
        "\t\t\t[",
        "\t\t\t\t300.0, 1.0, 0.0, 0.0,",
        "\t\t\t\t2.0, 3.0,",
        "\t\t\t],",
        "\t\t]",
        "\t}",
    ]
    for track in music_tracks.values():
        event_name = str(track["event"])
        sound_path = str(track["path"])
        duration_seconds = float(track["durationSeconds"])
        if not re.fullmatch(r"[A-Za-z][A-Za-z0-9.]*", event_name):
            raise ValueError(f"Invalid SMB music sound event: {event_name}")
        lines.extend(
            [
                f"\t{event_name} =",
                "\t{",
                '\t\tbase = "SwiftParticleMenu.SMB.Base"',
                f'\t\tvsnd_files_track_01 = "{sound_path}"',
                f"\t\tvsnd_duration = {duration_seconds:.6f}",
                "\t}",
            ]
        )
    lines.append("}")
    write_text(event_path, "\n".join(lines))
    return event_path


def canvas_frame(image: Image.Image) -> Image.Image:
    if image.width > CANVAS_WIDTH or image.height > GAME_HEIGHT:
        raise ValueError(
            f"Frame {image.size} does not fit the "
            f"{CANVAS_WIDTH}x{GAME_HEIGHT} NES viewport."
        )
    canvas = Image.new("RGBA", (CANVAS_WIDTH, CANVAS_HEIGHT), (0, 0, 0, 0))
    canvas.alpha_composite(image, (0, CANVAS_Y_OFFSET))
    return canvas


def exact_frame(image: Image.Image, size: int, label: str) -> Image.Image:
    if image.size != (size, size):
        raise ValueError(
            f"{label} frame must be {size}x{size}, got {image.size}."
        )
    return image


def pixel_scaled_frame(
    image: Image.Image,
    scale: int = PIXEL_SCALE,
) -> Image.Image:
    return image.resize(
        (image.width * scale, image.height * scale),
        Image.Resampling.NEAREST,
    )


def template(path: pathlib.Path, values: dict[str, Any]) -> str:
    content = path.read_text(encoding="utf-8")
    for key, value in values.items():
        content = content.replace("{{" + key + "}}", str(value))
    unresolved = sorted(set(re.findall(r"\{\{[A-Z0-9_]+\}\}", content)))
    if unresolved:
        raise ValueError(f"Unresolved template values in {path}: {unresolved}")
    return content


def mks_sequence(frame_names: list[str]) -> str:
    lines: list[str] = []
    for sequence, frame_name in enumerate(frame_names):
        if lines:
            lines.append("")
        lines.extend(
            (
                f"sequence {sequence}",
                "",
                f"frame {frame_name} 1",
                f"frame {frame_name} 1",
            )
        )
    return "\n".join(lines)


def vtex_definition(texture_name: str) -> str:
    return f"""<!-- dmx encoding keyvalues2_noids 1 format vtex 1 -->
"CDmeVtex"
{{
\t"m_inputTextureArray" "element_array"
\t[
\t\t"CDmeInputTexture"
\t\t{{
\t\t\t"m_name" "string" "InputTexture0"
\t\t\t"m_fileName" "string" "materials/swift_particle_menu/{texture_name}.mks"
\t\t\t"m_colorSpace" "string" "srgb"
\t\t\t"m_typeString" "string" "2D"
\t\t\t"m_imageProcessorArray" "element_array"
\t\t\t[
\t\t\t\t"CDmeImageProcessor"
\t\t\t\t{{
\t\t\t\t\t"m_algorithm" "string" "None"
\t\t\t\t\t"m_stringArg" "string" ""
\t\t\t\t\t"m_vFloat4Arg" "vector4" "0 0 0 0"
\t\t\t\t}}
\t\t\t]
\t\t}}
\t]
\t"m_outputTypeString" "string" "2D"
\t"m_outputFormat" "string" "RGBA8888"
\t"m_outputClearColor" "vector4" "0 0 0 0"
\t"m_nOutputMinDimension" "int" "0"
\t"m_nOutputMaxDimension" "int" "0"
\t"m_textureOutputChannelArray" "element_array"
\t[
\t\t"CDmeTextureOutputChannel"
\t\t{{
\t\t\t"m_inputTextureArray" "string_array" [ "InputTexture0" ]
\t\t\t"m_srcChannels" "string" "rgba"
\t\t\t"m_dstChannels" "string" "rgba"
\t\t\t"m_mipAlgorithm" "CDmeImageProcessor"
\t\t\t{{
\t\t\t\t"m_algorithm" "string" "Box"
\t\t\t\t"m_stringArg" "string" ""
\t\t\t\t"m_vFloat4Arg" "vector4" "0 0 0 0"
\t\t\t}}
\t\t\t"m_outputColorSpace" "string" "srgb"
\t\t}}
\t]
\t"m_vClamp" "vector3" "0 0 0"
\t"m_bNoLod" "bool" "1"
}}"""


def sequence_operator(control_point: int, component: int) -> str:
    return f"""\t\t{{
\t\t\t_class = "C_OP_SetFloat"
\t\t\tm_InputValue =
\t\t\t{{
\t\t\t\tm_nType = "PF_TYPE_CONTROL_POINT_COMPONENT"
\t\t\t\tm_nControlPoint = {control_point}
\t\t\t\tm_nVectorComponent = {component}
\t\t\t}}
\t\t\tm_nOutputField = 9
\t\t}},"""


def canvas_particle(
    template_path: pathlib.Path,
    *,
    texture_resource: str,
    sequence_cp: int | None = None,
    sequence_component: int = 0,
    x_cp: int = 33,
    x_component: int = 0,
    x_input0: float = -5.0,
    x_input1: float = 5.0,
    x_output0: float = -5.0,
    x_output1: float = 5.0,
    y_cp: int = 33,
    y_component: int = 1,
    y_input0: float = -5.0,
    y_input1: float = 5.0,
    y_output0: float = -5.0,
    y_output1: float = 5.0,
    depth_bias: float = 1.0,
    depth_sort_bias: float = 0.0,
    overlay_size: float = PIXEL_PERFECT_1080P_SIZE,
) -> str:
    operator = (
        sequence_operator(sequence_cp, sequence_component)
        if sequence_cp is not None
        else ""
    )
    values = {
        "TEXTURE_RESOURCE": texture_resource,
        "SEQUENCE_OPERATOR": operator,
        "CENTER_X_CP": x_cp,
        "CENTER_X_COMPONENT": x_component,
        "CENTER_X_INPUT0": f"{x_input0:.6f}",
        "CENTER_X_INPUT1": f"{x_input1:.6f}",
        "CENTER_X_OUTPUT0": f"{x_output0:.6f}",
        "CENTER_X_OUTPUT1": f"{x_output1:.6f}",
        "CENTER_Y_CP": y_cp,
        "CENTER_Y_COMPONENT": y_component,
        "CENTER_Y_INPUT0": f"{y_input0:.6f}",
        "CENTER_Y_INPUT1": f"{y_input1:.6f}",
        "CENTER_Y_OUTPUT0": f"{y_output0:.6f}",
        "CENTER_Y_OUTPUT1": f"{y_output1:.6f}",
        "DEPTH_BIAS": f"{depth_bias:.6f}",
        "DEPTH_SORT_BIAS": f"{depth_sort_bias:.6f}",
        "OVERLAY_SIZE": f"{overlay_size:.6f}",
    }
    return template(template_path, values)


def add_children(content: str, children: list[str]) -> str:
    closing = content.rfind("}")
    if closing < 0:
        raise ValueError("VPCF template has no closing brace.")
    refs = "\n".join(
        "\n".join(
            (
                "\t\t{",
                f'\t\t\tm_ChildRef = resource:"particles/swift_particle_menu/{child}"',
                "\t\t},",
            )
        )
        for child in children
    )
    block = f"""\tm_Children =
\t[
{refs}
\t]
"""
    return content[:closing] + block + content[closing:]


def emit_texture(
    materials: pathlib.Path,
    name: str,
    frames: list[Image.Image],
) -> None:
    frame_names: list[str] = []
    for sequence, frame in enumerate(frames):
        frame_name = f"{name}_{sequence:03d}.png"
        save_png(materials / frame_name, frame)
        frame_names.append(frame_name)
    write_text(materials / f"{name}.mks", mks_sequence(frame_names))
    write_text(materials / f"{name}.vtex", vtex_definition(name))


def sorted_metatiles(values: dict[str, str]) -> list[tuple[str, str]]:
    theme_order = {"overworld": 0, "underground": 1, "castle": 2, "water": 3}

    def key(entry: tuple[str, str]) -> tuple[int, int]:
        theme, metatile_id = entry[0].split(":", 1)
        return theme_order[theme], int(metatile_id)

    return sorted(values.items(), key=key)


def horizontally_clipped_tile_frame(
    frame: Image.Image,
    first_visible_x: int,
    last_visible_x: int,
) -> Image.Image:
    if not (
        0 <= first_visible_x <= last_visible_x <= TILE_SIZE_PIXELS
    ):
        raise ValueError(
            "Invalid horizontal tile clip range: "
            f"{first_visible_x}..{last_visible_x}"
        )

    if frame.size != (TILE_SIZE_PIXELS, TILE_SIZE_PIXELS):
        raise ValueError(
            "Edge-clipped tile frame must use the native 16x16 carrier."
        )

    clipped = Image.new("RGBA", frame.size, (0, 0, 0, 0))
    if first_visible_x == last_visible_x:
        return clipped

    strip = frame.crop(
        (
            first_visible_x,
            0,
            last_visible_x,
            frame.height,
        )
    )
    clipped.alpha_composite(strip, (first_visible_x, 0))
    return clipped


def append_unique_frame(
    frames: list[Image.Image],
    sequences_by_digest: dict[bytes, int],
    frame: Image.Image,
) -> int:
    digest = hashlib.sha256(frame.tobytes()).digest()
    existing = sequences_by_digest.get(digest)
    if existing is not None:
        return existing

    sequence = len(frames)
    frames.append(frame)
    sequences_by_digest[digest] = sequence
    return sequence


def collect_edge_used_tile_sequences(
    campaign: dict[str, Any],
    tile_sequences: dict[str, int],
    tile_frame_sequences: dict[str, int],
) -> set[int]:
    # Standalone coins always arrive from expanded metatiles $c2/$c3 with an
    # exact themed frame key, and collecting them replaces the cell with
    # Empty.  The runtime never synthesizes a frame-key-less Coin cell, so its
    # semantic fallback does not need 31 edge-clipped variants in every atlas.
    # Keeping the source frame and manifest key still preserves the complete
    # runtime enum contract while avoiding needless sequence-budget pressure.
    used = {
        sequence
        for key, sequence in tile_sequences.items()
        if key != "Coin"
    }
    for level in campaign.get("levels", []):
        theme = str(level.get("theme", "")).strip()
        for row in level.get("metatileRows", []):
            for metatile in row:
                frame_key = f"{theme}:{int(metatile)}"
                if frame_key not in tile_frame_sequences:
                    raise ValueError(
                        "Campaign references a missing tile frame: "
                        f"{frame_key}"
                    )
                used.add(tile_frame_sequences[frame_key])
    return used


def build_tile_edge_clip_atlas(
    base_frames: list[Image.Image],
    transparent_sequence: int,
    used_sequences: set[int],
    max_sequences: int = 1024,
) -> tuple[list[Image.Image], dict[str, int]]:
    if not base_frames:
        raise ValueError("Tile atlas cannot be empty.")
    if not 0 <= transparent_sequence < len(base_frames):
        raise ValueError("Transparent tile sequence is outside the base atlas.")

    if any(
        sequence < 0 or sequence >= len(base_frames)
        for sequence in used_sequences
    ):
        raise ValueError("Edge-clipped tile sequence is outside the base atlas.")

    retained_sequences = sorted(used_sequences | {transparent_sequence})
    frames: list[Image.Image] = []
    sequences_by_digest: dict[bytes, int] = {}
    base_sequences = [0] * len(base_frames)
    for base_sequence in retained_sequences:
        base_sequences[base_sequence] = append_unique_frame(
            frames,
            sequences_by_digest,
            base_frames[base_sequence],
        )
    transparent_atlas_sequence = base_sequences[transparent_sequence]
    for base_sequence in range(len(base_frames)):
        if base_sequence not in used_sequences:
            base_sequences[base_sequence] = transparent_atlas_sequence

    mapping_size = len(base_frames) * TILE_SIZE_PIXELS
    left_sequences = [transparent_atlas_sequence] * mapping_size
    right_sequences = [transparent_atlas_sequence] * mapping_size

    for base_sequence, frame in enumerate(base_frames):
        mapping_start = base_sequence * TILE_SIZE_PIXELS
        left_sequences[mapping_start] = base_sequences[base_sequence]
        right_sequences[mapping_start] = transparent_atlas_sequence
        if base_sequence not in used_sequences:
            continue

        for offset in range(1, TILE_SIZE_PIXELS):
            left_sequences[mapping_start + offset] = append_unique_frame(
                frames,
                sequences_by_digest,
                horizontally_clipped_tile_frame(
                    frame,
                    offset,
                    TILE_SIZE_PIXELS,
                ),
            )
            right_sequences[mapping_start + offset] = append_unique_frame(
                frames,
                sequences_by_digest,
                horizontally_clipped_tile_frame(
                    frame,
                    0,
                    offset,
                ),
            )

    if len(frames) > max_sequences:
        raise ValueError(
            "The Source 2 tile-atlas sequence budget is "
            f"{max_sequences}, but the "
            f"deduplicated SMB tile edge atlas requires {len(frames)}. "
            "Split the campaign or tile atlas before adding more levels."
        )

    contract = {
        "baseSequenceCount": len(base_frames),
        "baseSequences": base_sequences,
        "maxSubTileOffset": TILE_SIZE_PIXELS - 1,
        "transparentSequence": transparent_atlas_sequence,
        "atlasSequenceCount": len(frames),
        "leftSequences": left_sequences,
        "rightSequences": right_sequences,
    }
    return frames, contract


def partition_tile_sets(
    campaign: dict[str, Any],
    base_frames: list[Image.Image],
    transparent_sequence: int,
    tile_sequences: dict[str, int],
    tile_frame_sequences: dict[str, int],
) -> tuple[dict[str, list[dict[str, Any]]], dict[str, str]]:
    """Greedily group levels into ResourceCompiler-safe per-theme atlases."""

    # Auxiliary pipe, bonus, cloud, water and transition areas render through
    # the same runtime as formal courses and therefore need their own atlas
    # mapping as well.
    indexed_levels = list(
        enumerate([
            *campaign.get("levels", []),
            *campaign.get("areas", []),
        ])
    )
    groups: list[tuple[str, list[tuple[int, dict[str, Any]]], set[int]]] = []
    for campaign_index, level in indexed_levels:
        theme = str(level.get("theme", "overworld")).strip().lower()
        used = collect_edge_used_tile_sequences(
            {"levels": [level]},
            tile_sequences,
            tile_frame_sequences,
        )
        groups.append((theme, [(campaign_index, level)], used))

    while True:
        best: tuple[
            tuple[int, int, int],
            int,
            int,
            set[int],
        ] | None = None
        for first in range(len(groups)):
            theme, first_levels, first_used = groups[first]
            for second in range(first + 1, len(groups)):
                second_theme, second_levels, second_used = groups[second]
                if second_theme != theme:
                    continue
                combined = first_used | second_used
                try:
                    atlas_frames, _contract = build_tile_edge_clip_atlas(
                        base_frames,
                        transparent_sequence,
                        combined,
                        MAX_TILE_ATLAS_SEQUENCES,
                    )
                except ValueError:
                    continue
                overlap = len(first_used) + len(second_used) - len(combined)
                earliest = -min(
                    first_levels[0][0],
                    second_levels[0][0],
                )
                score = (overlap, -len(atlas_frames), earliest)
                if best is None or score > best[0]:
                    best = (score, first, second, combined)
        if best is None:
            break

        _score, first, second, combined = best
        theme, first_levels, _first_used = groups[first]
        _second_theme, second_levels, _second_used = groups[second]
        merged_levels = sorted(
            [*first_levels, *second_levels],
            key=lambda pair: pair[0],
        )
        groups[first] = (theme, merged_levels, combined)
        groups.pop(second)

    groups.sort(key=lambda group: group[1][0][0])
    theme_totals: dict[str, int] = {}
    for theme, _levels, _used in groups:
        theme_totals[theme] = theme_totals.get(theme, 0) + 1
    theme_ordinals: dict[str, int] = {}
    tile_sets: dict[str, list[dict[str, Any]]] = {}
    level_tile_sets: dict[str, str] = {}
    for theme, level_pairs, _used in groups:
        ordinal = theme_ordinals.get(theme, 0)
        theme_ordinals[theme] = ordinal + 1
        tile_set_key = (
            theme
            if theme_totals[theme] == 1
            else f"{theme}_{ordinal}"
        )
        levels = [level for _index, level in level_pairs]
        tile_sets[tile_set_key] = levels
        for level in levels:
            level_id = str(level.get("id", "")).strip()
            if not level_id:
                raise ValueError("Campaign level is missing its id.")
            level_tile_sets[level_id] = tile_set_key
    return tile_sets, level_tile_sets


def generate_materials(
    source: pathlib.Path,
    materials: pathlib.Path,
    manifest: dict[str, Any],
    campaign: dict[str, Any],
) -> tuple[
    dict[str, int],
    dict[str, int],
    dict[str, int],
    dict[str, dict[str, int]],
    dict[str, dict[str, int]],
    dict[str, str],
    dict[str, int],
]:
    materials.mkdir(parents=True, exist_ok=True)
    for stale in materials.glob("smb_private_*"):
        if stale.is_file():
            stale.unlink()

    hud = manifest["hud"]
    background_sources = manifest.get("backgrounds") or {
        "overworld": manifest["background"]
    }
    background_frames: list[Image.Image] = []
    background_sequences: dict[str, int] = {}
    background_theme_names = {
        "overworld": "Overworld",
        "underground": "Underground",
        "water": "Water",
        "castle": "Castle",
    }
    for theme, runtime_theme in background_theme_names.items():
        relative = background_sources.get(
            theme,
            background_sources.get("overworld", manifest["background"]),
        )
        background = load_asset(source, relative)
        background.alpha_composite(load_asset(source, hud["static"]))
        background_sequences[runtime_theme] = len(background_frames)
        background_frames.append(pixel_scaled_frame(canvas_frame(background)))
    emit_texture(
        materials,
        "smb_private_background",
        background_frames,
    )

    transparent = Image.new(
        "RGBA", (CANVAS_WIDTH, CANVAS_HEIGHT), (0, 0, 0, 0)
    )
    emit_texture(materials, "smb_private_transparent", [transparent])

    tile_frames: list[Image.Image] = []
    tile_frame_sequences_by_digest: dict[bytes, int] = {}
    tile_sequences: dict[str, int] = {}
    tile_frame_sequences: dict[str, int] = {}
    for key, relative in manifest["tiles"].items():
        tile_sequences[key] = append_unique_frame(
            tile_frames,
            tile_frame_sequences_by_digest,
            exact_frame(
                load_asset(source, relative),
                TILE_SIZE_PIXELS,
                f"Tile {key}",
            ),
        )
    for key, relative in sorted_metatiles(manifest.get("metatiles", {})):
        tile_frame_sequences[key] = append_unique_frame(
            tile_frames,
            tile_frame_sequences_by_digest,
            exact_frame(
                load_asset(source, relative),
                TILE_SIZE_PIXELS,
                f"Metatile {key}",
            ),
        )
    tile_sets, level_tile_sets = partition_tile_sets(
        campaign,
        tile_frames,
        tile_sequences["Empty"],
        tile_sequences,
        tile_frame_sequences,
    )
    tile_edge_clips: dict[str, dict[str, int]] = {}
    for tile_set_key, levels in tile_sets.items():
        edge_used_sequences = collect_edge_used_tile_sequences(
            {"levels": levels},
            tile_sequences,
            tile_frame_sequences,
        )
        tile_atlas_frames, tile_edge_clip = build_tile_edge_clip_atlas(
            tile_frames,
            tile_sequences["Empty"],
            edge_used_sequences,
            MAX_TILE_ATLAS_SEQUENCES,
        )
        emit_texture(
            materials,
            f"smb_private_tiles_{TILE_RESOURCE_REVISION}_{tile_set_key}",
            [
                pixel_scaled_frame(frame, TILE_TEXTURE_PIXEL_SCALE)
                for frame in tile_atlas_frames
            ],
        )
        tile_edge_clips[tile_set_key] = tile_edge_clip

    actor_frames = [
        Image.new(
            "RGBA",
            (ACTOR_SIZE_PIXELS, ACTOR_SIZE_PIXELS),
            (0, 0, 0, 0),
        )
    ]
    sprite_sequences: dict[str, int] = {}
    sprite_visible_bounds: dict[str, dict[str, int]] = {}
    for key, relative in manifest["sprites"].items():
        frame = exact_frame(
            load_asset(source, relative),
            ACTOR_SIZE_PIXELS,
            f"Actor {key}",
        )
        alpha_bounds = frame.getchannel("A").getbbox()
        if alpha_bounds is None:
            raise ValueError(f"Actor {key} has no visible pixels.")
        left, top, right, bottom = alpha_bounds
        sprite_sequences[key] = len(actor_frames)
        sprite_visible_bounds[key] = {
            "left": left,
            "top": top,
            "right": right,
            "bottom": bottom,
        }
        actor_frames.append(frame)
    emit_texture(
        materials,
        "smb_private_actors",
        [pixel_scaled_frame(frame) for frame in actor_frames],
    )

    digit_frames = [
        pixel_scaled_frame(
            exact_frame(
                load_asset(source, hud["digits"][str(digit)]),
                HUD_DIGIT_SIZE_PIXELS,
                f"HUD digit {digit}",
            )
        )
        for digit in range(10)
    ]
    emit_texture(materials, "smb_private_hud_digits", digit_frames)

    settlement_frames = [
        pixel_scaled_frame(transparent),
        pixel_scaled_frame(canvas_frame(load_asset(source, hud["courseClear"]))),
    ]
    for optional_key in ("worldClear", "gameComplete"):
        relative = hud.get(optional_key)
        if relative:
            settlement_frames.append(
                pixel_scaled_frame(canvas_frame(load_asset(source, relative)))
            )
    emit_texture(
        materials,
        "smb_private_settlement",
        settlement_frames,
    )
    settlement_digit_frames = [
        pixel_scaled_frame(
            Image.new(
                "RGBA",
                (HUD_DIGIT_SIZE_PIXELS, HUD_DIGIT_SIZE_PIXELS),
                (0, 0, 0, 0),
            )
        ),
        *digit_frames,
    ]
    emit_texture(
        materials,
        "smb_private_settlement_digits",
        settlement_digit_frames,
    )

    return (
        tile_sequences,
        tile_frame_sequences,
        sprite_sequences,
        sprite_visible_bounds,
        tile_edge_clips,
        level_tile_sets,
        background_sequences,
    )


def generate_particles(
    particles: pathlib.Path,
    template_path: pathlib.Path,
    tile_set_keys: list[str],
) -> None:
    particles.mkdir(parents=True, exist_ok=True)
    for stale in particles.glob("smb_*.vpcf"):
        stale.unlink()
    transparent_resource = (
        "materials/swift_particle_menu/smb_private_transparent.vtex"
    )
    background_resource = (
        "materials/swift_particle_menu/smb_private_background.vtex"
    )
    actor_resource = (
        "materials/swift_particle_menu/smb_private_actors.vtex"
    )
    digit_resource = (
        "materials/swift_particle_menu/smb_private_hud_digits.vtex"
    )
    settlement_resource = (
        "materials/swift_particle_menu/smb_private_settlement.vtex"
    )
    settlement_digit_resource = (
        "materials/swift_particle_menu/"
        "smb_private_settlement_digits.vtex"
    )

    write_text(
        particles / "smb_background_root.vpcf",
        canvas_particle(
            template_path,
            texture_resource=background_resource,
            sequence_cp=1,
            sequence_component=0,
            depth_bias=0.0,
            depth_sort_bias=BACKGROUND_DEPTH_SORT_BIAS,
        ),
    )

    for tile_set_key in tile_set_keys:
        tile_resource = (
            "materials/swift_particle_menu/"
            f"smb_private_tiles_{TILE_RESOURCE_REVISION}_{tile_set_key}.vtex"
        )
        tile_group_children: dict[tuple[int, int], list[str]] = {
            (row, group): []
            for row in range(FIRST_TILE_ROW, TILE_ROWS)
            for group in range(TILE_GROUPS_PER_ROW)
        }
        for row in range(FIRST_TILE_ROW, TILE_ROWS):
            for column in range(TILE_COLUMNS):
                tile_group = column // TILES_PER_GROUP
                local_column = column % TILES_PER_GROUP
                control_point = 1 + local_column // 3
                component = local_column % 3
                name = (
                    f"smb_{TILE_RESOURCE_REVISION}_{tile_set_key}_tile_"
                    f"r{row:02d}_c{column:02d}.vpcf"
                )
                tile_group_children[(row, tile_group)].append(name)
                x1 = (
                    column * TILE_SIZE_PIXELS
                    + TILE_SIZE_PIXELS / 2
                    - CANVAS_WIDTH / 2
                ) / (TILE_SIZE_PIXELS / 2)
                x0 = x1 - (
                    TILE_SIZE_PIXELS / (TILE_SIZE_PIXELS / 2)
                )
                tile_center_y = (
                    CANVAS_Y_OFFSET
                    + row * TILE_SIZE_PIXELS
                    + TILE_SIZE_PIXELS / 2
                )
                y = (
                    CANVAS_HEIGHT / 2 - tile_center_y
                ) / (TILE_SIZE_PIXELS / 2)
                write_text(
                    particles / name,
                    canvas_particle(
                        template_path,
                        texture_resource=tile_resource,
                        sequence_cp=control_point,
                        sequence_component=component,
                        x_cp=33,
                        x_component=0,
                        x_input0=-16,
                        x_input1=0,
                        x_output0=x0,
                        x_output1=x1,
                        y_cp=33,
                        y_component=1,
                        y_input0=0,
                        y_input1=14,
                        y_output0=y,
                        y_output1=y,
                        depth_bias=0.5,
                        overlay_size=TILE_OVERLAY_SIZE,
                    ),
                )
        for (row, group), children in tile_group_children.items():
            root = add_children(
                canvas_particle(
                    template_path,
                    texture_resource=transparent_resource,
                    depth_bias=0.0,
                    depth_sort_bias=TILE_DEPTH_SORT_BIAS,
                ),
                children,
            )
            write_text(
                particles
                / (
                    f"smb_{TILE_RESOURCE_REVISION}_{tile_set_key}_tile_"
                    f"r{row:02d}_g{group:02d}_root.vpcf"
                ),
                root,
            )

    actor_group_children: list[list[str]] = [
        [] for _ in range(ACTOR_GROUPS)
    ]
    for slot in range(ACTOR_SLOTS):
        actor_group = slot // ACTORS_PER_GROUP
        control_point = slot % ACTORS_PER_GROUP + 1
        name = f"smb_actor_{slot:02d}.vpcf"
        actor_group_children[actor_group].append(name)
        write_text(
            particles / name,
            canvas_particle(
                template_path,
                texture_resource=actor_resource,
                sequence_cp=control_point,
                sequence_component=2,
                x_cp=control_point,
                x_component=0,
                x_input0=0,
                x_input1=CANVAS_WIDTH,
                x_output0=-7,
                x_output1=9,
                y_cp=control_point,
                y_component=1,
                y_input0=0,
                y_input1=GAME_HEIGHT,
                y_output0=6.5,
                y_output1=-8.5,
                depth_bias=1.0,
                overlay_size=ACTOR_OVERLAY_SIZE,
            ),
        )
    for group, children in enumerate(actor_group_children):
        actor_root = add_children(
            canvas_particle(
                template_path,
                texture_resource=transparent_resource,
                depth_bias=0.0,
                depth_sort_bias=ACTOR_DEPTH_SORT_BIAS,
            ),
            children,
        )
        write_text(
            particles / f"smb_actor_group_{group:02d}_root.vpcf",
            actor_root,
        )

    hud_slots = (
        (24, 16),
        (32, 16),
        (40, 16),
        (48, 16),
        (56, 16),
        (64, 16),
        (104, 16),
        (112, 16),
        (200, 16),
        (208, 16),
        (216, 16),
    )
    hud_children: list[str] = []
    for index, (x, y) in enumerate(hud_slots):
        control_point = 1 + index // 3
        component = index % 3
        name = f"smb_hud_digit_{index:02d}.vpcf"
        hud_children.append(name)
        x_offset = (
            x + HUD_DIGIT_SIZE_PIXELS / 2 - CANVAS_WIDTH / 2
        ) / (HUD_DIGIT_SIZE_PIXELS / 2)
        digit_center_y = (
            CANVAS_Y_OFFSET + y + HUD_DIGIT_SIZE_PIXELS / 2
        )
        y_offset = (
            CANVAS_HEIGHT / 2 - digit_center_y
        ) / (HUD_DIGIT_SIZE_PIXELS / 2)
        write_text(
            particles / name,
            canvas_particle(
                template_path,
                texture_resource=digit_resource,
                sequence_cp=control_point,
                sequence_component=component,
                x_cp=33,
                x_component=0,
                x_input0=0,
                x_input1=1,
                x_output0=x_offset,
                x_output1=x_offset,
                y_cp=33,
                y_component=1,
                y_input0=0,
                y_input1=1,
                y_output0=y_offset,
                y_output1=y_offset,
                depth_bias=2.0,
                overlay_size=HUD_DIGIT_OVERLAY_SIZE,
            ),
        )
    hud_root = add_children(
        canvas_particle(
            template_path,
            texture_resource=transparent_resource,
            depth_bias=2.0,
            depth_sort_bias=HUD_DEPTH_SORT_BIAS,
        ),
        hud_children,
    )
    write_text(particles / "smb_hud_dynamic_root.vpcf", hud_root)

    world_hud_children: list[str] = []
    for index, (x, y) in enumerate(((152, 16), (168, 16))):
        name = f"smb_world_hud_digit_{index:02d}.vpcf"
        world_hud_children.append(name)
        x_offset = (
            x + HUD_DIGIT_SIZE_PIXELS / 2 - CANVAS_WIDTH / 2
        ) / (HUD_DIGIT_SIZE_PIXELS / 2)
        digit_center_y = (
            CANVAS_Y_OFFSET + y + HUD_DIGIT_SIZE_PIXELS / 2
        )
        y_offset = (
            CANVAS_HEIGHT / 2 - digit_center_y
        ) / (HUD_DIGIT_SIZE_PIXELS / 2)
        write_text(
            particles / name,
            canvas_particle(
                template_path,
                texture_resource=digit_resource,
                sequence_cp=1,
                sequence_component=index,
                x_cp=33,
                x_component=0,
                x_input0=0,
                x_input1=1,
                x_output0=x_offset,
                x_output1=x_offset,
                y_cp=33,
                y_component=1,
                y_input0=0,
                y_input1=1,
                y_output0=y_offset,
                y_output1=y_offset,
                depth_bias=2.0,
                overlay_size=HUD_DIGIT_OVERLAY_SIZE,
            ),
        )
    world_hud_root = add_children(
        canvas_particle(
            template_path,
            texture_resource=transparent_resource,
            depth_bias=2.0,
            depth_sort_bias=HUD_DEPTH_SORT_BIAS,
        ),
        world_hud_children,
    )
    write_text(
        particles / "smb_world_hud_dynamic_root.vpcf",
        world_hud_root,
    )

    settlement_slots = (
        *((104 + index * 8, 128) for index in range(5)),
        *((96 + index * 8, 168) for index in range(6)),
    )
    settlement_children: list[str] = []
    for index, (x, y) in enumerate(settlement_slots):
        control_point = 1 + index // 3
        component = index % 3
        name = f"smb_settlement_digit_{index:02d}.vpcf"
        settlement_children.append(name)
        x_offset = (
            x + HUD_DIGIT_SIZE_PIXELS / 2 - CANVAS_WIDTH / 2
        ) / (HUD_DIGIT_SIZE_PIXELS / 2)
        digit_center_y = (
            CANVAS_Y_OFFSET + y + HUD_DIGIT_SIZE_PIXELS / 2
        )
        y_offset = (
            CANVAS_HEIGHT / 2 - digit_center_y
        ) / (HUD_DIGIT_SIZE_PIXELS / 2)
        write_text(
            particles / name,
            canvas_particle(
                template_path,
                texture_resource=settlement_digit_resource,
                sequence_cp=control_point,
                sequence_component=component,
                x_cp=33,
                x_component=0,
                x_input0=0,
                x_input1=1,
                x_output0=x_offset,
                x_output1=x_offset,
                y_cp=33,
                y_component=1,
                y_input0=0,
                y_input1=1,
                y_output0=y_offset,
                y_output1=y_offset,
                depth_bias=2.0,
                overlay_size=HUD_DIGIT_OVERLAY_SIZE,
            ),
        )
    settlement_root = add_children(
        canvas_particle(
            template_path,
            texture_resource=settlement_resource,
            sequence_cp=4,
            sequence_component=2,
            depth_bias=0.0,
            depth_sort_bias=SETTLEMENT_DEPTH_SORT_BIAS,
        ),
        settlement_children,
    )
    write_text(
        particles / "smb_settlement_root.vpcf",
        settlement_root,
    )


def main() -> int:
    args = parse_args()
    source = args.source.resolve()
    materials = args.materials.resolve()
    particles = args.particles.resolve()
    sounds = args.sounds.resolve()
    soundevents = args.soundevents.resolve()
    output_manifest = args.manifest.resolve()
    campaign_path = args.campaign.resolve()
    source_manifest_path = source / "source_manifest.json"
    if not source_manifest_path.is_file():
        raise FileNotFoundError(source_manifest_path)
    source_manifest = read_json(source_manifest_path)
    if source_manifest.get("schemaVersion") != 1:
        raise ValueError("Unsupported private source manifest schema.")
    if not campaign_path.is_file():
        raise FileNotFoundError(campaign_path)
    campaign = read_json(campaign_path)
    if campaign.get("schemaVersion") != 1:
        raise ValueError("Unsupported private campaign schema.")

    template_path = (
        pathlib.Path(__file__).resolve().parent
        / "templates"
        / "particles"
        / "smb_canvas_sprite.vpcf.tmpl"
    )
    (
        tile_sequences,
        tile_frame_sequences,
        sprite_sequences,
        sprite_visible_bounds,
        tile_edge_clips,
        level_tile_sets,
        background_sequences,
    ) = generate_materials(
        source,
        materials,
        source_manifest,
        campaign,
    )
    generate_particles(
        particles,
        template_path,
        list(tile_edge_clips),
    )
    event_sounds, music_tracks = generate_sounds(
        source,
        sounds,
        source_manifest,
    )
    music_soundevent_path = generate_music_soundevents(
        soundevents,
        music_tracks,
    )

    local_manifest = {
        "schemaVersion": 1,
        "installed": True,
        "assetPackId": source_manifest["packId"],
        "source": "private-local-user-assets",
        "notice": (
            "Generated locally from the user's ROM and sound archive. "
            "Do not commit, publish, package, or redistribute this file or its resources."
        ),
        "renderContract": {
            "viewportTiles": [VIEWPORT_TILE_COLUMNS, TILE_ROWS],
            "tileSizePixels": TILE_SIZE_PIXELS,
            "tileRows": TILE_ROWS,
            "particleTileRows": TILE_ROWS - FIRST_TILE_ROW,
            "tilesPerRow": TILE_COLUMNS,
            "scrollBufferColumns": TILE_COLUMNS - VIEWPORT_TILE_COLUMNS,
            "tileGroupsPerRow": TILE_GROUPS_PER_ROW,
            "actorSlots": ACTOR_SLOTS,
            "actorGroups": ACTOR_GROUPS,
            "hudGroups": 1,
            "worldHudGroups": 1,
            "settlementGroups": 1,
            "fixedSimulationHz": 60,
            "canvasPixels": [CANVAS_WIDTH, CANVAS_HEIGHT],
            "gamePixels": [CANVAS_WIDTH, GAME_HEIGHT],
            "pixelScale": PIXEL_SCALE,
            "backgroundFramePixels": [
                CANVAS_WIDTH * PIXEL_SCALE,
                CANVAS_HEIGHT * PIXEL_SCALE,
            ],
            "tileFramePixels": [
                TILE_SIZE_PIXELS * TILE_TEXTURE_PIXEL_SCALE,
                TILE_SIZE_PIXELS * TILE_TEXTURE_PIXEL_SCALE,
            ],
            "actorFramePixels": [
                ACTOR_SIZE_PIXELS * PIXEL_SCALE,
                ACTOR_SIZE_PIXELS * PIXEL_SCALE,
            ],
            "hudDigitFramePixels": [
                HUD_DIGIT_SIZE_PIXELS * PIXEL_SCALE,
                HUD_DIGIT_SIZE_PIXELS * PIXEL_SCALE,
            ],
            "settlementFramePixels": [
                CANVAS_WIDTH * PIXEL_SCALE,
                CANVAS_HEIGHT * PIXEL_SCALE,
            ],
            "settlementDigitFramePixels": [
                HUD_DIGIT_SIZE_PIXELS * PIXEL_SCALE,
                HUD_DIGIT_SIZE_PIXELS * PIXEL_SCALE,
            ],
            "overlaySize1080p": PIXEL_PERFECT_1080P_SIZE,
        },
        "tileEdgeClips": tile_edge_clips,
        "levelTileSets": level_tile_sets,
        "backgroundSequences": background_sequences,
        "resources": {
            "background": (
                "particles/swift_particle_menu/smb_background_root.vpcf"
            ),
            "tileGroups": (
                "particles/swift_particle_menu/"
                f"smb_{TILE_RESOURCE_REVISION}_{{0}}_tile_"
                "r{1:D2}_g{2:D2}_root.vpcf"
            ),
            "actorGroups": (
                "particles/swift_particle_menu/"
                "smb_actor_group_{0:D2}_root.vpcf"
            ),
            "hud": (
                "particles/swift_particle_menu/"
                "smb_hud_dynamic_root.vpcf"
            ),
            "worldHud": (
                "particles/swift_particle_menu/"
                "smb_world_hud_dynamic_root.vpcf"
            ),
            "settlement": (
                "particles/swift_particle_menu/"
                "smb_settlement_root.vpcf"
            ),
        },
        "tileSequences": tile_sequences,
        "tileFrameSequences": tile_frame_sequences,
        "spriteSequences": sprite_sequences,
        "spriteVisibleBounds": sprite_visible_bounds,
        "eventSounds": event_sounds,
        "musicTracks": music_tracks,
    }
    write_text(
        output_manifest,
        json.dumps(local_manifest, ensure_ascii=False, indent=2),
    )
    print(
        f"Generated private Source 2 pack {local_manifest['assetPackId']}: "
        f"{len(tile_sequences)} semantic tile sequences, "
        f"{len(tile_frame_sequences)} themed metatile sequences, "
        f"{len(tile_edge_clips)} tile sets "
        f"({sum(contract['atlasSequenceCount'] for contract in tile_edge_clips.values())} "
        "edge-clipped atlas sequences), "
        f"{len(sprite_sequences)} actor sequences with visible bounds, "
        f"{len(event_sounds)} event sounds, "
        f"{len(music_tracks)} music tracks."
    )
    print(f"Local runtime manifest: {output_manifest}")
    print(f"Local music sound events: {music_soundevent_path}")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as error:
        print(f"ERROR: {error}", file=sys.stderr)
        raise SystemExit(1) from error
