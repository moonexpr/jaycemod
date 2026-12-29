#!/usr/bin/env python3
"""Draw HL2's, CS:S's and Black Mesa's weapons as TF2 kill icons, in PhotoCraft.

  kill_icons_art.py          draw every sheet and write their layout

Each icon is a side view in TF2's kill icon look (its HUD/d_images): a flat
cream silhouette, muzzle to the right toward the victim, its panel lines cut
in, and a dimmer burst at the muzzle. The designs below are in TF2's units, a
96 x 32 cell, and drawn SCALE times that. PhotoCraft (photocraft-cli, run
headless) draws every icon as a shape layer with an inner shadow, once in the
cream and once in the dark of TF2's dneg_images (the light box of a kill the
player took part in), and keeps each sheet's layered master in
.workbench/artifacts/kill_icons/.

A sheet a game: HL2's weapons (hl2_), the cstrike_weapons addon's (css_) and
the Workshop's Black Mesa pack's (bmesa_), so a change to one game's icons
has clients download that sheet alone.

Writes, under the gamemode:
  content/materials/sandcastle/kill_icons/<game>_<hash>.png, <game>_<hash>_neg.png
      the sheets, named for what they hold so a client downloads a changed
      one again; the last ones are removed
  Sandcastle's gamemode/includes/kill_icons_sheet.lua   their layout, in TF2's
      scripts/mod_textures.txt format, which Sandcastle's includes/kill_icons.lua reads

Needs photocraft-cli on PATH.
"""
from __future__ import annotations

import hashlib
import json
import math
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Sequence, Tuple

ROOT = Path(__file__).resolve().parents[2]
# GMod mounts a gamemode's content/ as game content; the addon's own root is
# not mounted where the server and the game run (server_root.py links the
# gamemode alone)
GAMEMODE = ROOT / "addons" / "sandcastle" / "gamemodes" / "wetsands"
CONTENT = GAMEMODE / "content"
# The sheets are named for what they hold: a client downloads a file it does
# not have, never one it has that has changed (ws/sv_content.lua sends them).
SHEETS = CONTENT / "materials" / "sandcastle" / "kill_icons"
# The layout ships as Lua, which clients are sent fresh every join: Sandcastle's, whose kill feed
# draws them.
LAYOUT = ROOT / "addons" / "sandcastle" / "gamemodes" / "sandcastle" / "gamemode" / "includes" / "kill_icons_sheet.lua"
MASTERS = ROOT / ".workbench" / "artifacts" / "kill_icons"

UNIT_TALL = 32  # TF2's kill icon height, in the units the designs are drawn in
SCALE = 2
CELL_TALL = UNIT_TALL * SCALE
MARGIN = 4  # pixels either side of an icon in its cell
SHEET_WIDE = 1024  # a sheet is this wide, and as tall as its rows need, to a power of two

# TF2's own: d_images' cream, dneg_images' dark.
CREAM = "#e8e0b8"
DARK = "#383820"
FLASH_OPACITY = 0.5

Point = Tuple[float, float]


class ArtError(Exception):
    pass


@dataclass(frozen=True)
class Part:
    """One subpath: added to the silhouette, or cut out of what is drawn before it."""

    knots: Tuple[Point, ...]
    op: str = "combine"


@dataclass(frozen=True)
class Icon:
    name: str  # the entity class whose kill it marks
    parts: Tuple[Part, ...]
    flash: Tuple[Part, ...] = ()

    def bounds(self) -> Tuple[float, float, float, float]:
        points = [p for part in self.parts + self.flash for p in part.knots]
        xs, ys = [x for x, _ in points], [y for _, y in points]
        return min(xs), min(ys), max(xs), max(ys)


@dataclass(frozen=True)
class Cell:
    """An icon's place on the sheet, in pixels, and how its units map there."""

    icon: Icon
    x: int
    y: int
    w: int
    h: int
    margin: int

    def place(self, p: Point) -> Point:
        left = self.icon.bounds()[0]
        return (self.x + self.margin + (p[0] - left) * SCALE, self.y + p[1] * SCALE)


# Shapes, in units

def rect(x: float, y: float, w: float, h: float) -> Tuple[Point, ...]:
    return ((x, y), (x + w, y), (x + w, y + h), (x, y + h))


def circle(cx: float, cy: float, r: float, n: int = 20) -> Tuple[Point, ...]:
    return tuple((cx + r * math.cos(2 * math.pi * i / n), cy + r * math.sin(2 * math.pi * i / n)) for i in range(n))


def ellipse(cx: float, cy: float, rx: float, ry: float, n: int = 24) -> Tuple[Point, ...]:
    return tuple((cx + rx * math.cos(2 * math.pi * i / n), cy + ry * math.sin(2 * math.pi * i / n)) for i in range(n))


def arc(cx: float, cy: float, r: float, start: float, end: float, step: float = 15) -> Tuple[Point, ...]:
    """Points on a circle from start to end degrees (y down, 0 at the right)."""
    count = max(1, round(abs(end - start) / step))
    return tuple(
        (cx + r * math.cos(math.radians(start + (end - start) * i / count)),
         cy + r * math.sin(math.radians(start + (end - start) * i / count)))
        for i in range(count + 1)
    )


def thick(line: Sequence[Point], width: float) -> Tuple[Point, ...]:
    """An open polyline as the outline of a band width across, mitred at its bends."""
    half = width / 2
    left, right = [], []
    for i, (x, y) in enumerate(line):
        normals = []
        if i > 0:
            normals.append(_normal(line[i - 1], line[i]))
        if i < len(line) - 1:
            normals.append(_normal(line[i], line[i + 1]))
        nx, ny = sum(n[0] for n in normals), sum(n[1] for n in normals)
        length = math.hypot(nx, ny)
        nx, ny = nx / length, ny / length
        miter = half / (nx * normals[0][0] + ny * normals[0][1])
        left.append((x + nx * miter, y + ny * miter))
        right.append((x - nx * miter, y - ny * miter))
    return tuple(left + right[::-1])


def _normal(a: Point, b: Point) -> Point:
    dx, dy = b[0] - a[0], b[1] - a[1]
    length = math.hypot(dx, dy)
    return (-dy / length, dx / length)


def burst(cx: float, cy: float, outer: float, inner: float, spikes: int) -> Tuple[Point, ...]:
    """A muzzle flash: a star, squashed to half its height."""
    points = []
    for i in range(spikes * 2):
        r = outer if i % 2 == 0 else inner
        a = math.pi * i / spikes
        points.append((cx + r * math.cos(a), cy + r * math.sin(a) * 0.5))
    return tuple(points)


def guard(outer: Sequence[Point], hole: Sequence[Point], trigger: Sequence[Point]) -> Tuple[Part, ...]:
    """A trigger guard: its ring, the hole through it and the trigger in the hole."""
    return (Part(tuple(outer)), Part(tuple(hole), "subtract"), Part(thick(trigger, 1.1)))


def cuts(*shapes: Tuple[Point, ...]) -> Tuple[Part, ...]:
    return tuple(Part(s, "subtract") for s in shapes)


def solid(*shapes: Tuple[Point, ...]) -> Tuple[Part, ...]:
    return tuple(Part(s) for s in shapes)


def pose(parts: Sequence[Part], about: Point, at: Point, scale: float = 1, degrees: float = 0,
         flip: bool = False) -> Tuple[Part, ...]:
    """A design moved from about to at: flipped upside down if asked, scaled, then
    turned degrees counter-clockwise on screen (y down)."""
    c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))

    def place(p: Point) -> Point:
        dx, dy = (p[0] - about[0]) * scale, (p[1] - about[1]) * scale * (-1 if flip else 1)
        return (at[0] + dx * c + dy * s, at[1] - dx * s + dy * c)

    return tuple(Part(tuple(place(k) for k in part.knots), part.op) for part in parts)


# Parts the guns share, in units

def grip(x: float, y: float, w: float, h: float, back: float = 3) -> Tuple[Point, ...]:
    """A pistol grip hanging from (x, y), its foot back toward the shooter."""
    return ((x, y), (x + w, y), (x + w - back, y + h), (x - back, y + h))


def magazine(x: float, y: float, w: float, h: float, lean: float = 0, curve: float = 0) -> Tuple[Point, ...]:
    """A magazine hanging from (x, y), its foot lean toward the muzzle, its waist bowed back by curve."""
    return ((x, y), (x + w, y), (x + w + lean / 2 - curve, y + h / 2), (x + w + lean, y + h),
            (x + lean, y + h), (x + lean / 2 - curve, y + h / 2))


def scope(x: float, y: float, length: float, tall: float = 3.5, down_to: float = 8) -> Tuple[Tuple[Point, ...], ...]:
    """A telescopic sight: its tube, flared at both ends, on two mounts reaching down to the receiver."""
    return (
        rect(x, y, length, tall),
        ((x - 2, y - 0.6), (x, y), (x, y + tall), (x - 2, y + tall + 0.6)),
        ((x + length, y), (x + length + 2, y - 0.6), (x + length + 2, y + tall + 0.6), (x + length, y + tall)),
        rect(x + 3, y + tall, 3, down_to - y - tall), rect(x + length - 6, y + tall, 3, down_to - y - tall),
    )


def trigger_guard(x: float, y: float, w: float = 8, h: float = 5) -> Tuple[Part, ...]:
    """A trigger guard hanging from (x, y) under a receiver, w across and h deep."""
    return guard(
        ((x, y), (x + w, y), (x + w - 1, y + h - 1.5), (x + w - 3.5, y + h), (x + 2, y + h), (x - 0.5, y + h - 1.5)),
        ((x + 1.5, y + 1.3), (x + w - 1.5, y + 1.3), (x + w - 2.3, y + h - 1.8), (x + w - 4, y + h - 1.2),
         (x + 2.5, y + h - 1.2), (x + 1, y + h - 1.8)),
        ((x + 3.5, y + 1.3), (x + 4, y + h - 1.5)),
    )


def flash(x: float, y: float, outer: float = 7, inner: float = 3, spikes: int = 7) -> Tuple[Part, ...]:
    return solid(burst(x, y, outer, inner, spikes))


def serrations(x: float, y: float, count: int, step: float, w: float = 0.8, h: float = 4.5) -> Tuple[Part, ...]:
    """Slots cut into a slide, a handguard or a heat shield: count of them, step apart."""
    return cuts(*(rect(x + i * step, y, w, h) for i in range(count)))


# The icons, in units on TF2's 96 x 32 cell, muzzle right

PISTOL = Icon(
    "weapon_pistol",
    solid(
        rect(14, 8, 44, 7), rect(58, 9, 2, 5), rect(15, 6.5, 3, 1.5), rect(54, 7, 2, 1),
        ((11, 9), (14, 8.5), (14, 12), (12, 12)),
        rect(18, 15, 38, 3),
        ((18, 17), (33, 17), (29, 30), (15, 30)),
    )
    + guard(((33, 17), (44, 17), (43, 21), (39, 23.5), (34, 23.5), (32, 21)),
            ((35, 18.5), (41.5, 18.5), (40.5, 20.5), (38.5, 22), (35.5, 22), (34.5, 20.5)),
            ((37, 18.5), (37.5, 21)))
    + cuts(rect(17, 9, 0.8, 4.5), rect(19, 9, 0.8, 4.5), rect(21, 9, 0.8, 4.5), rect(24, 14.6, 32, 0.7)),
    solid(burst(70, 11.5, 8, 3.5, 7)),
)

MAGNUM = Icon(
    "weapon_357",
    solid(
        rect(42, 8, 34, 5), rect(42, 6.5, 34, 1.5), rect(42, 13, 34, 2.5),
        ((71, 6.5), (74, 4.5), (76, 4.5), (76, 6.5)),
        ((24, 7), (42, 7), (42, 17), (26, 18), (24, 15)),
        ((21, 4), (25, 3.5), (28, 8), (24, 9)),
        ((24, 15), (32, 16), (31, 20), (27, 30), (18, 30), (17.5, 27), (21, 20)),
    )
    + guard(((32, 16), (40, 16), (39, 21), (35, 22.5), (32, 21)),
            ((33.5, 17.3), (38.5, 17.3), (37.8, 20.2), (35, 21.2), (33.3, 20)),
            ((35.5, 17.3), (36, 20)))
    + cuts(*(rect(46 + i * 6, 6.8, 2.5, 0.9) for i in range(5)))
    + cuts(rect(44, 12.7, 32, 0.6), rect(28.5, 8, 0.7, 9.5), rect(41, 8, 0.7, 9.5), rect(30, 12.4, 10, 0.7),
           circle(25.5, 21, 0.9, 10)),
    solid(burst(86, 10.5, 7, 3, 7)),
)

SMG = Icon(
    "weapon_smg1",
    solid(
        ((18, 8), (60, 8), (62, 10), (62, 15), (18, 15)),
        rect(22, 5.5, 34, 2.5), rect(62, 9.5, 9, 3), rect(70, 9, 3, 4),
        ((52, 15), (57, 15), (56.5, 25), (52.5, 25)),
        ((32, 15), (41, 15), (40, 30), (31, 30)),
        rect(8, 9.5, 10, 2), rect(8, 12.5, 10, 1.5), ((4, 7), (8, 7), (8, 17), (5, 17)),
    )
    + guard(((41, 15), (48, 15), (47.5, 19), (41, 19.5)),
            ((42, 15.8), (47, 15.8), (46.5, 18.3), (42, 18.6)),
            ((43.5, 15.8), (44, 18)))
    + cuts(*(rect(24 + i * 4, 5.4, 1.5, 1.2) for i in range(8)))
    + cuts(rect(20, 11.2, 40, 0.6), rect(36, 9.5, 8, 1.5)),
    solid(burst(81, 11, 7, 3, 7)),
)

PULSE_RIFLE = Icon(
    "weapon_ar2",
    solid(
        rect(56, 8.5, 30, 3), rect(84, 7.5, 3, 5),
        ((16, 9), (24, 6), (56, 6), (62, 9), (62, 16), (50, 18), (26, 18), (16, 16)),
        ((56, 12), (74, 12), (74, 14.5), (62, 17)),
        ((16, 9), (16, 16), (9, 23), (3, 23), (3, 19.5), (10, 12)),
        ((36, 18), (43, 18), (41, 28), (34, 28)),
    )
    + cuts(circle(26, 12, 4))
    + solid(circle(26, 12, 2.6))
    + cuts(circle(26, 12, 1.2, 12), rect(32, 11.6, 22, 0.6), rect(42, 7.6, 12, 0.6)),
    solid(burst(92, 10, 6, 2.5, 7)),
)

SHOTGUN = Icon(
    "weapon_shotgun",
    solid(
        ((20, 9), (46, 9), (46, 17), (22, 17), (20, 15)),
        rect(46, 9, 38, 3), rect(46, 12.5, 32, 3), rect(78, 12.5, 2, 3), rect(81, 7.8, 2, 1.2),
        ((52, 11.5), (68, 11.5), (69, 13), (69, 17), (68, 18.5), (52, 18.5), (51, 17), (51, 13)),
        ((22, 16), (31, 16), (26, 28), (15, 28), (16, 25)),
    )
    + guard(((31, 16), (39, 16), (38, 20), (34, 21.5), (30, 20)),
            ((32, 17.2), (37.5, 17.2), (36.8, 19.3), (34, 20.4), (31.8, 19.3)),
            ((34, 17.2), (34.5, 19.5)))
    + cuts(*(rect(54 + i * 3, 12.5, 0.8, 5) for i in range(5)))
    + cuts(rect(22, 12.6, 24, 0.6), rect(30, 10, 8, 1.6)),
    solid(burst(90, 10.5, 6, 2.6, 7)),
)

CROSSBOW = Icon(
    "weapon_crossbow",
    solid(
        ((2, 13), (10, 11), (30, 11.5), (30, 17), (10, 17), (2, 19)),
        rect(30, 11.5, 40, 4.5),
        ((26, 17), (33, 17), (31, 27), (24, 27)),
        rect(40, 16, 12, 4),
        rect(30, 5, 22, 3.5), ((28, 4.5), (30, 5), (30, 8.5), (28, 9)), ((52, 5), (55, 4), (55, 9.5), (52, 8.5)),
        rect(34, 8.5, 2, 3), rect(46, 8.5, 2, 3),
        thick(((70, 13), (71, 9), (70, 5), (67, 2)), 2),
        thick(((70, 14.5), (71, 19), (70, 24), (67, 28)), 2),
        thick(((67, 2), (58, 13.5)), 0.6), thick(((58, 14.5), (67, 28)), 0.6),
        rect(40, 13.2, 48, 1.2), ((88, 12.4), (92, 13.8), (88, 15.2)),
    )
    + cuts(rect(32, 13.8, 6, 0.6), rect(42, 17.6, 8, 0.6)),
)

# Drawn level, then turned so its hook is at the top right and its claw at the
# bottom left, rising toward the victim.
CROWBAR = Icon(
    "weapon_crowbar",
    pose(
        solid(thick(((86, 11.5), (80, 15.5)) + arc(14, 10.5, 5, 90, 330), 3))
        + cuts(rect(20, 15.2, 58, 0.5)),
        about=(50, 13), at=(50, 15.6), degrees=192,
    ),
)

# Drawn level, then rising toward the victim as the crowbar does.
STUNSTICK_MIDDLE = (50, 16)

STUNSTICK = Icon(
    "weapon_stunstick",
    pose(
        solid(
            rect(8, 13, 22, 6), rect(6, 13.5, 2, 5), rect(29, 11.5, 3, 9),
            ((32, 14.5), (78, 15), (78, 17), (32, 17.5)),
            ((78, 13.5), (84, 13.5), (86, 15), (86, 17), (84, 18.5), (78, 18.5)),
        )
        + cuts(*(rect(11 + i * 4, 13, 0.9, 6) for i in range(5)))
        + cuts(rect(80, 13.5, 0.8, 5)),
        STUNSTICK_MIDDLE, at=(50, 18), degrees=12,
    ),
    pose(
        solid(
            thick(((86, 12), (89, 9), (88, 12), (92, 8)), 1),
            thick(((87, 19.5), (90, 22.5), (89, 20), (93, 23.5)), 1),
            thick(((88, 16), (91, 15), (90, 16.5), (94, 16)), 1),
        ),
        STUNSTICK_MIDDLE, at=(50, 18), degrees=12,
    ),
)

# One grenade, about its middle; the icon throws three, large to small, each
# tumbling its own way, as TF2's projectile kill icons show theirs.
GRENADE = (
    solid(
        ((41, 10), (42, 8), (54, 8), (55, 10), (55, 28), (54, 29.5), (42, 29.5), (41, 28)),
        rect(43, 5, 10, 3),
        thick(((53, 5.5), (57, 6.5), (57.5, 20)), 1.6),
    )
    + cuts(*(rect(41, 12 + i * 4, 14, 0.8) for i in range(4)))
    + cuts(circle(48, 6.5, 1, 10))
    + solid(circle(39, 5, 2.6))
    + cuts(circle(39, 5, 1.4, 12))
)
GRENADE_MIDDLE = (48, 16)

FRAG = Icon(
    "weapon_frag",
    pose(GRENADE, GRENADE_MIDDLE, at=(14, 16), scale=0.85, degrees=14)
    + pose(GRENADE, GRENADE_MIDDLE, at=(34, 17.5), scale=0.62, degrees=-12)
    + pose(GRENADE, GRENADE_MIDDLE, at=(50, 19), scale=0.45, degrees=24),
)

RPG = Icon(
    "weapon_rpg",
    solid(
        rect(10, 9, 64, 6),
        ((2, 6.5), (10, 9), (10, 15), (2, 17.5)),
        ((74, 8), (82, 7.5), (82, 16.5), (74, 16)),
        ((32, 15), (39, 15), (37, 26), (30, 26)),
        rect(50, 15, 4, 8), rect(58, 15, 12, 4.5), rect(28, 5, 12, 4),
    )
    + cuts(circle(68, 17.2, 1, 10), rect(30, 6, 3, 2), rect(12, 11.7, 60, 0.6)),
    solid(burst(88, 12, 6, 3, 7)),
)

PHYSCANNON = (
    solid(
        ((10, 10), (16, 6), (44, 6), (48, 9), (48, 22), (44, 25), (16, 25), (10, 21)),
        thick(((18, 6.5), (21, 2.5), (40, 2.5), (43, 6.5)), 2),
        ((14, 24), (22, 24), (20, 30), (12, 30)),
        rect(48, 10, 10, 11),
        ((56, 9), (63, 4.5), (80, 5.5), (82, 7.5), (66, 8.5), (58, 12)),
        ((56, 22), (63, 26.5), (80, 25.5), (82, 23.5), (66, 22.5), (58, 19)),
        ((58, 14.5), (78, 14.8), (80, 15.5), (78, 16.2), (58, 16.5)),
    )
    + cuts(circle(30, 15.5, 5.5))
    + solid(circle(30, 15.5, 4))
    + cuts(circle(30, 15.5, 1.5, 12), rect(48, 15.2, 10, 0.6))
)

GRAVITY_GUN = Icon(
    "weapon_physcannon",
    PHYSCANNON,
    solid(burst(88, 15.5, 6, 3, 8)),
)

# A prop's kill: the gravity gun, smaller, punting a crate toward the victim.
CRATE = solid(rect(0, 0, 18, 18)) + cuts(rect(2.5, 2.5, 13, 13)) + solid(thick(((3, 15), (15, 3)), 2.4))

PROP = Icon(
    "prop_physics",
    pose(PHYSCANNON, (46, 16), at=(34, 17), scale=0.7)
    + pose(CRATE, (9, 9), at=(74, 15), degrees=10),
    pose(solid(burst(88, 15.5, 6, 3, 8)), (88, 15.5), at=(62.5, 17), scale=0.8),
)


def _pod(cx: float, cy: float) -> Tuple[Point, ...]:
    points = []
    for i in range(30):
        a = 2 * math.pi * i / 30
        r = 8.5 + 1.2 * math.sin(5 * a) + 0.6 * math.cos(3 * a)
        points.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return tuple(points)


BUGBAIT = Icon(
    "weapon_bugbait",
    solid(_pod(48, 17))
    + cuts(thick(((44, 13), (47, 11.5), (50, 12)), 0.7), thick(((45, 20), (49, 21.5), (52, 19)), 0.7)),
    solid(circle(60, 10, 1.2, 10), circle(62.5, 15, 0.9, 10), circle(60, 22, 1, 10)),
)

SLAM = Icon(
    "weapon_slam",
    solid(
        ((30, 13), (31, 12), (61, 12), (62, 13), (62, 24), (61, 25), (31, 25), (30, 24)),
        ((34, 12), (36, 9), (56, 9), (58, 12)),
    )
    + cuts(rect(35, 10.8, 22, 0.6), circle(57, 21, 0.9, 10), circle(54, 21, 0.9, 10), rect(31, 16, 30, 0.6)),
    solid(rect(62, 18, 30, 0.8)),
)

# Halloween: a pumpkin bomb bursting, the Horsemann's head and his axe, and
# MONOCULUS firing. A boss's kill shows the boss (foundation.kill_icons).

# A jack-o'-lantern about (30, 19): three lobes, a stem, its face cut through.
JACK = (
    solid(ellipse(22, 19, 8, 10), ellipse(38, 19, 8, 10), ellipse(30, 19, 10, 11),
          thick(((30, 9), (31, 5.5), (34, 3.5)), 2.4))
    + cuts(
        ((22.5, 16), (28, 16), (25.5, 11.5)), ((32, 16), (37.5, 16), (34.5, 11.5)),
        ((29, 19.5), (31, 19.5), (30, 17.5)),
        ((21, 21.5), (39, 21.5), (37, 26), (34.5, 24), (32, 27), (30, 24.5), (28, 27), (25.5, 24), (23, 26)),
    )
)

PUMPKIN_BOMB = Icon(
    "tf_pumpkin_bomb",
    JACK,
    solid(burst(56, 19, 11, 5, 10)),
)

HORSEMANN = Icon(
    "headless_hatman",
    pose(JACK, (30, 17), at=(16, 17), scale=0.85)
    + solid(
        rect(34, 15, 40, 2.8),  # the handle
        ((70, 11), (76, 9), (82, 3.5), (86.5, 6), (89, 11), (90, 16.4), (89, 22), (86.5, 27), (82, 29.5),
         (76, 23.5), (70, 21.5)),  # the blade, its edge curved toward the victim
        ((70, 12), (63, 9.5), (66, 15)),  # its back spike
    )
    + cuts(thick(((81, 6), (84.5, 11), (85.5, 16.4), (84.5, 22), (81, 27)), 0.7), circle(76, 16.4, 1.8, 12)),
)

MONOCULUS = Icon(
    "eyeball_boss",
    solid(circle(26, 18, 12, 32),
          ((17, 9), (14, 1.5), (21, 7)), ((35, 9), (38, 1.5), (31, 7)))  # its horns
    + cuts(circle(30, 18, 7.5, 28))
    + solid(circle(30, 18, 6, 24))
    + cuts(circle(31, 18, 2.6, 16)),
    solid(burst(50, 18, 9, 4, 9)),
)


# An impact's kill (ws/sv_hits.lua's strike): a figure thrown head first into
# a brick wall, its arms and legs trailing, the wall cracked where it struck;
# the dim speed lines behind it in the flash's place.
WALL_X = 74
IMPACT = Icon(
    "ws_impact",
    solid(rect(WALL_X, 1, 8, 30))
    + cuts(
        rect(WALL_X, 8, 8, 0.7), rect(WALL_X, 16, 8, 0.7), rect(WALL_X, 24, 8, 0.7),
        rect(WALL_X + 4, 1, 0.7, 7), rect(WALL_X + 2, 8.7, 0.7, 7.3), rect(WALL_X + 5.5, 16.7, 0.7, 7.3),
        rect(WALL_X + 3, 24.7, 0.7, 6.3),
        thick(((WALL_X, 14), (WALL_X + 3, 11), (WALL_X + 4.5, 6)), 0.8),
        thick(((WALL_X, 14), (WALL_X + 3.5, 16.5), (WALL_X + 5, 21)), 0.8),
    )
    + solid(
        circle(WALL_X - 4.5, 14, 3.6),  # the head, against the wall
        thick(((WALL_X - 9, 14.5), (52, 16)), 6),  # the body
        thick(((WALL_X - 11, 12.5), (58, 8.5), (49, 6)), 2.4),  # an arm flung back
        thick(((WALL_X - 11, 17.5), (59, 21.5), (50, 23.5)), 2.4),  # the other
        thick(((53, 14.5), (42, 11), (31, 9.5)), 3.2),  # a leg trailing
        thick(((53, 17.5), (43, 21), (33, 24.5)), 3.2),  # the other
    ),
    solid(rect(6, 9, 18, 0.9), rect(2, 15.5, 22, 0.9), rect(8, 22, 18, 0.9)),
)


# The headcrab a player plays (player_hl2_headcrab), mid-leap toward the victim: its sack of a body,
# front legs reaching, hind legs trailing, the mouth under it cut in.
HEADCRAB = Icon(
    "weapon_sand_headcrab",
    solid(
        ellipse(47, 14, 12, 7.5),
        thick(((54, 17), (62, 13), (68, 20)), 2.6),
        thick(((51, 19), (58, 21), (63, 27)), 2.4),
        thick(((40, 18), (32, 15), (27, 22)), 2.6),
        thick(((43, 20), (37, 23), (33, 28)), 2.4),
    )
    + cuts(thick(((42, 19.5), (47, 21), (52, 19.5)), 0.9), thick(((39, 10), (45, 8.2), (52, 9)), 0.7)),
)


HL2_ICONS = (PISTOL, MAGNUM, SMG, PULSE_RIFLE, SHOTGUN, CROSSBOW, CROWBAR, STUNSTICK, FRAG, RPG, GRAVITY_GUN, PROP,
             BUGBAIT, SLAM, PUMPKIN_BOMB, HORSEMANN, MONOCULUS, IMPACT, HEADCRAB)


# CS:S's weapons (addons/cstrike_weapons), by class. Pistols' slides sit at y 8..15 as HL2's; long
# guns' receivers at y 8..16, their stocks back to x 2 and their muzzles about x 86.

# Pistols

def glock_parts(squared: bool) -> Tuple[Part, ...]:
    """A Glock: a squared slide (the 17's) or one with a selector step (the 18's), a blocky grip."""
    slide = rect(16, 8, 42, 7) if squared else ((16, 8), (58, 8), (58, 15), (16, 15), (16, 9.5), (18, 9.5), (18, 8))
    return (
        solid(slide, rect(58, 9.5, 2, 4), rect(17, 6.8, 3, 1.2), rect(55, 7, 2, 1),
              rect(20, 15, 36, 2.5), grip(20, 17, 14, 13, back=4))
        + trigger_guard(34, 17, 9, 5.5)
        + serrations(18, 9, 4, 1.6) + cuts(rect(26, 14.6, 30, 0.6), rect(40, 9.5, 8, 2))
    )


GLOCK = Icon("weapon_glock", glock_parts(squared=False), flash(70, 11.5, 8, 3.5))

USP = Icon(
    "weapon_usp",
    solid(
        rect(12, 7.5, 46, 8), rect(58, 9.5, 2, 4), rect(13, 6.3, 3, 1.2), rect(55, 6.5, 2, 1),
        ((17, 15.5), (56, 15.5), (56, 18), (34, 18), (34, 17), (17, 17)),  # the frame and its rail
        grip(18, 17, 14, 13, back=4),
    )
    + trigger_guard(32, 17, 10, 5.5)
    + serrations(14, 9, 5, 1.6, h=5) + cuts(rect(22, 14.4, 34, 0.6), rect(40, 16, 14, 0.6)),
    flash(70, 11.5, 8, 3.5),
)

P228 = Icon(
    "weapon_p228",
    solid(
        rect(18, 8, 36, 7), rect(54, 9.5, 2, 4), rect(19, 6.8, 3, 1.2), rect(51, 7, 2, 1),
        rect(21, 15, 31, 2.5), grip(21, 17, 13, 12, back=3.5),
    )
    + trigger_guard(34, 17, 8, 5)
    + serrations(20, 9, 4, 1.6) + cuts(rect(26, 14.6, 26, 0.6)),
    flash(66, 11.5, 7.5, 3.2),
)

DEAGLE = Icon(
    "weapon_deagle",
    solid(
        ((10, 6.5), (62, 6.5), (62, 15), (10, 15)), rect(62, 8.5, 2, 5), rect(11, 5.2, 3, 1.3), rect(59, 5.5, 2, 1),
        ((18, 15), (60, 15), (60, 17.5), (18, 17.5)), grip(18, 17.5, 15, 13, back=4),
    )
    + trigger_guard(33, 17.5, 10, 6)
    + serrations(12, 8, 5, 1.8, h=5.5) + cuts(rect(26, 14.4, 34, 0.6), rect(40, 8, 12, 1.2), rect(44, 10.5, 10, 2)),
    flash(74, 11, 9, 4, 8),
)

# One Beretta, drawn about its slide's middle; the icon holds two, one over the other, as the Elites are held.
BERETTA = (
    solid(rect(16, 8, 42, 7), rect(58, 9.5, 2, 4), rect(17, 6.8, 3, 1.2), rect(55, 7, 2, 1),
          rect(19, 15, 36, 2.5), grip(19, 17, 13, 13, back=4))
    + trigger_guard(32, 17, 9, 5.5)
    + serrations(18, 9, 4, 1.6) + cuts(rect(30, 8.8, 20, 3.2), rect(24, 14.6, 30, 0.6))  # the open slide
)

ELITE = Icon(
    "weapon_elite",
    pose(BERETTA, (37, 11.5), at=(30, 9), scale=0.66) + pose(BERETTA, (37, 11.5), at=(50, 19), scale=0.66),
    pose(flash(70, 11.5, 8, 3.5), (70, 11.5), at=(52, 9), scale=0.66)
    + pose(flash(70, 11.5, 8, 3.5), (70, 11.5), at=(72, 19), scale=0.66),
)

FIVESEVEN = Icon(
    "weapon_fiveseven",
    solid(
        rect(14, 8.5, 44, 6), rect(58, 10, 2, 3.5), rect(15, 7.3, 3, 1.2), rect(55, 7.5, 2, 1),
        rect(18, 14.5, 38, 2.5), grip(19, 17, 13, 13, back=4.5),
    )
    + trigger_guard(32, 17, 9, 5.5)
    + serrations(16, 9.5, 4, 1.6, h=4) + cuts(rect(24, 14.1, 32, 0.6), rect(38, 10, 8, 1.5)),
    flash(70, 11.5, 7.5, 3.2),
)

# Sub-machine guns

MAC10 = Icon(
    "weapon_mac10",
    solid(
        rect(24, 8, 40, 9), rect(64, 10.5, 10, 4), rect(66, 7.5, 2, 3),  # the box, its barrel and front sight
        rect(8, 9.5, 16, 1.8), rect(8, 14, 16, 1.8), rect(6, 9, 2, 7),  # the wire stock, folded back
        grip(40, 17, 10, 14, back=2.5),
    )
    + trigger_guard(29, 17, 9, 5)
    + cuts(rect(28, 10, 10, 2.5), rect(54, 9.5, 6, 2), rect(42, 19, 6, 0.6), rect(41, 21, 6, 0.6), rect(40.5, 23, 6, 0.6),
           rect(40, 25, 6, 0.6), rect(39.5, 27, 6, 0.6)),  # the ejection port, the sight slot, the magazine's rounds
    flash(82, 12.5, 8, 3.5),
)

TMP = Icon(
    "weapon_tmp",
    solid(
        ((20, 8), (60, 8), (64, 10), (64, 16), (46, 16), (40, 19), (20, 19)),  # the sloped polymer body
        rect(64, 10.5, 10, 4), rect(62, 6.5, 2, 2), rect(26, 6.5, 2, 2),
        grip(44, 16, 10, 14, back=3),
    )
    + trigger_guard(33, 19, 8, 4.5)
    + cuts(rect(30, 10, 10, 2.5), rect(22, 13, 20, 0.6), rect(52, 9.5, 8, 2)),
    flash(82, 12.5, 8, 3.5),
)


def mp5_parts(launcher: bool) -> Tuple[Part, ...]:
    """An MP5 with its stock collapsed; Black Mesa's with its grenade launcher under the handguard."""
    parts = (
        solid(
            rect(20, 8, 42, 8), rect(62, 10, 12, 4), rect(68, 6.5, 2, 3.5), rect(66, 6, 6, 1),  # the receiver, barrel, front sight ring
            ((44, 16), (62, 16), (60, 20), (46, 20)),  # the handguard
            magazine(34, 16, 8, 14, lean=5, curve=2),
            grip(20, 16, 10, 13, back=3),
            rect(8, 9, 12, 1.5), rect(8, 13.5, 12, 1.5), rect(4, 8, 4, 8),  # the stock's rails and butt
        )
        + trigger_guard(30, 16, 4, 4)
        + cuts(rect(40, 10, 6, 2.5), rect(22, 9.5, 36, 0.6), rect(48, 17.5, 10, 0.6))
    )
    if launcher:
        parts += (
            solid(((42, 20), (66, 20), (68, 21), (68, 25), (66, 26), (42, 26)), rect(40, 20, 4, 6))  # the tube under the handguard
            + cuts(rect(44, 22.6, 22, 0.7), circle(66, 23, 1.6, 12))
        )
    return parts


MP5NAVY = Icon("weapon_mp5navy", mp5_parts(launcher=False), flash(82, 12, 8, 3.5))

UMP45 = Icon(
    "weapon_ump45",
    solid(
        rect(18, 7, 46, 10), rect(64, 10, 10, 4), rect(60, 4.5, 2, 2.5), rect(24, 4.5, 2, 2.5),  # the boxy receiver and its sights
        rect(48, 17, 16, 3),  # the handguard
        magazine(38, 17, 8, 13, lean=1),
        grip(20, 17, 10, 13, back=3),
        rect(4, 8, 14, 2), rect(4, 8, 2.5, 9), rect(4, 15, 14, 2),  # the skeleton stock, folded
    )
    + trigger_guard(30, 17, 7, 4.5)
    + cuts(rect(26, 7.8, 36, 1), rect(40, 10, 6, 2.5), rect(22, 12.5, 40, 0.6), rect(52, 18, 10, 0.6)),
    flash(82, 12, 8, 3.5),
)

P90 = Icon(
    "weapon_p90",
    solid(
        ((10, 8), (70, 8), (74, 11), (74, 16), (60, 22), (44, 22), (42, 30), (30, 30), (28, 22), (10, 22)),  # the bullpup body
        rect(22, 5.5, 40, 2.5), rect(74, 11.5, 8, 3),  # the magazine along the top, the barrel
        rect(36, 3.5, 12, 2),  # the sight bridge
    )
    + cuts(ellipse(22, 16.5, 4, 2.5), rect(30, 23, 8, 2), rect(24, 6.3, 36, 0.6), rect(48, 10, 20, 0.6),
           rect(56, 17, 12, 0.6)),  # the thumbhole, the trigger slot, the rounds' line and the panel lines
    flash(90, 13, 7, 3),
)

# Rifles

GALIL = Icon(
    "weapon_galil",
    solid(
        rect(20, 8, 36, 8), rect(40, 6, 30, 2), rect(56, 10, 28, 3), rect(78, 6, 2, 4),  # the receiver, gas tube, barrel, front sight
        ((56, 13), (72, 13), (72, 17), (56, 18)),  # the handguard
        magazine(34, 16, 10, 14, lean=5, curve=2),
        grip(22, 16, 9, 13, back=3),
        rect(4, 9, 16, 1.6), rect(4, 13.4, 16, 1.6), ((2, 8.5), (4, 8.5), (4, 15.5), (2, 15.5)),  # the folding stock
    )
    + trigger_guard(31, 16, 4, 4)
    + cuts(rect(22, 9.5, 32, 0.6), rect(40, 11, 8, 2.5), rect(58, 15, 12, 0.6)),
    flash(92, 11.5, 6, 2.6),
)

FAMAS = Icon(
    "weapon_famas",
    solid(
        ((8, 10), (60, 10), (60, 16), (48, 22), (28, 24), (8, 22)),  # the bullpup body
        rect(16, 5, 44, 2.5), rect(18, 7.5, 2.5, 2.5), rect(56, 7.5, 2.5, 2.5),  # the long carry handle
        rect(60, 11, 26, 3), rect(78, 8, 2, 3),  # the barrel and front sight
        magazine(26, 22, 8, 8, lean=1),  # behind the grip
        grip(36, 16, 9, 12, back=3),
        rect(62, 14, 18, 1), rect(80, 13.5, 2, 2),  # the bipod, folded under the barrel
    )
    + trigger_guard(45, 16, 5, 4)
    + cuts(rect(18, 5.8, 40, 0.6), rect(10, 13, 40, 0.6), rect(30, 17, 8, 2)),
    flash(92, 12.5, 6, 2.6),
)

AK47 = Icon(
    "weapon_ak47",
    solid(
        rect(20, 8, 36, 8), rect(56, 6.5, 22, 2), rect(56, 10, 26, 3), rect(77, 5.5, 2, 4.5),  # the receiver, gas tube, barrel, front sight
        ((82, 9.5), (86, 8.5), (86, 13.5), (82, 13)),  # the slanted muzzle brake
        rect(56, 13, 20, 4.5),  # the handguard
        magazine(34, 16, 10, 14, lean=6, curve=2.5),
        grip(22, 16, 9, 13, back=3),
        ((4, 9), (20, 9), (20, 16), (4, 18.5), (2, 18.5), (2, 9.5)),  # the wooden stock
    )
    + trigger_guard(31, 16, 4, 4)
    + cuts(rect(22, 9.5, 32, 0.6), rect(44, 10.5, 8, 2.5), rect(58, 15, 16, 0.6), rect(6, 11, 12, 0.6)),
    flash(92, 11.5, 6, 2.6),
)

M4A1 = Icon(
    "weapon_m4a1",
    solid(
        rect(22, 8, 34, 8), rect(26, 5, 22, 3), rect(28, 7.5, 2.5, 1), rect(44, 7.5, 2.5, 1),  # the receiver and carry handle
        rect(56, 10, 28, 3), ((70, 5), (74, 5), (73, 10), (71, 10)),  # the barrel and front sight
        ((56, 8.5), (70, 8.5), (71, 12), (70, 16), (56, 16)),  # the round handguard
        magazine(36, 16, 8, 14, lean=-2),
        grip(22, 16, 9, 13, back=3),
        ((2, 8.5), (22, 8.5), (22, 14), (8, 14), (4, 17), (2, 17)),  # the collapsible stock
    )
    + trigger_guard(31, 16, 5, 4.5)
    + cuts(rect(24, 9.5, 30, 0.6), rect(42, 10.5, 8, 2.5), rect(58, 12, 11, 0.6), rect(58, 10, 11, 0.6), rect(58, 14, 11, 0.6),
           rect(4, 10, 16, 0.6)),
    flash(92, 11.5, 6, 2.6),
)

SG552 = Icon(
    "weapon_sg552",
    solid(
        rect(20, 8, 36, 8), rect(56, 10, 24, 3), rect(74, 6.5, 2, 3.5),  # the receiver, barrel, front sight
        *scope(28, 3.5, 20),
        ((56, 13), (70, 13), (70, 17), (56, 17)),  # the handguard
        magazine(34, 16, 10, 14, lean=5, curve=2),
        grip(22, 16, 9, 13, back=3),
        ((2, 9), (20, 9), (20, 11), (6, 11), (6, 15.5), (20, 15.5), (20, 17.5), (2, 17.5)),  # the folding skeleton stock
    )
    + trigger_guard(31, 16, 4, 4)
    + cuts(rect(22, 9.5, 32, 0.6), rect(42, 10.5, 8, 2.5), rect(58, 15, 10, 0.6), rect(31, 4.5, 14, 0.6)),
    flash(88, 11.5, 6, 2.6),
)

AUG = Icon(
    "weapon_aug",
    solid(
        ((6, 12), (14, 8), (50, 8), (58, 12), (58, 16), (44, 22), (32, 24), (14, 24), (6, 20)),  # the teardrop body
        rect(26, 3.5, 18, 3), rect(28, 6.5, 2.5, 1.5), rect(40, 6.5, 2.5, 1.5),  # the integral sight
        rect(58, 10, 26, 3), ((58, 13), (64, 13), (63, 20), (59, 20)),  # the barrel and folded foregrip
        magazine(16, 22, 8, 8, lean=1),  # behind the grip
        grip(34, 16, 9, 12, back=3),
    )
    + trigger_guard(43, 16, 5, 4)
    + cuts(ellipse(22, 16, 4, 3), rect(28, 4.5, 14, 0.6), rect(10, 13, 40, 0.6), rect(60, 15, 20, 0.6)),
    flash(92, 11.5, 6, 2.6),
)

M249 = Icon(
    "weapon_m249",
    solid(
        rect(18, 7, 40, 10), rect(28, 4, 12, 2.5), rect(30, 6.5, 2, 0.5), rect(38, 6.5, 2, 0.5),  # the receiver and carry handle
        rect(58, 10, 28, 3), rect(58, 8.5, 14, 1.5), rect(80, 6, 2, 4),  # the barrel, its heat shield, front sight
        thick(((60, 13), (82, 16.5)), 1.2), thick(((60, 14.5), (80, 18)), 1.2),  # the bipod, folded
        rect(30, 17, 18, 10),  # the ammunition box
        grip(20, 17, 8, 12, back=3),
        ((2, 8), (18, 8), (18, 16), (2, 18.5)),  # the stock
    )
    + trigger_guard(28, 17, 4, 4)
    + serrations(60, 8.7, 5, 2.6, w=1.2, h=1.1)
    + cuts(rect(20, 9, 36, 0.6), rect(36, 11, 8, 3), rect(32, 19, 14, 0.6), rect(32, 24, 14, 0.6), rect(4, 10.5, 12, 0.6)),
    flash(92, 11.5, 7, 3),
)

# Sniper rifles

SCOUT = Icon(
    "weapon_scout",
    solid(
        ((2, 10), (18, 9), (30, 9), (30, 17), (20, 17), (10, 22), (2, 20)),  # the stock
        rect(30, 9, 24, 7), rect(54, 11, 34, 2.5), rect(84, 8.5, 1.5, 2.5),  # the receiver, the slim barrel, front sight
        *scope(28, 4, 22, tall=3.2, down_to=9),
        thick(((48, 13), (52, 17.5)), 1.4), rect(40, 16, 8, 4),  # the bolt handle, the magazine
        grip(26, 17, 8, 7, back=3),
    )
    + cuts(rect(31, 5, 16, 0.6), rect(32, 10, 18, 0.6), rect(4, 12, 12, 0.6)),
    flash(92, 12, 5, 2.2),
)

AWP = Icon(
    "weapon_awp",
    solid(
        ((2, 8), (10, 7), (20, 7), (30, 8), (30, 18), (22, 18), (12, 24), (2, 22)),  # the stock, its cheek riser
        rect(30, 8, 26, 9), rect(56, 11, 30, 3), rect(84, 10, 4, 5),  # the receiver, barrel and muzzle brake
        *scope(26, 2.5, 28, tall=4),
        thick(((50, 13), (54, 18)), 1.5), rect(38, 17, 10, 6),  # the bolt handle, the magazine
        grip(22, 18, 8, 8, back=3),
    )
    + cuts(rect(29, 3.5, 22, 0.6), rect(32, 9.5, 20, 0.6), rect(4, 10, 14, 0.6), rect(58, 12.5, 24, 0.6)),
    flash(92, 12.5, 6, 2.6),
)

G3SG1 = Icon(
    "weapon_g3sg1",
    solid(
        rect(18, 8, 36, 8), rect(54, 10, 30, 3), rect(75, 5, 3, 5),  # the receiver, barrel, the front sight hood
        *scope(26, 3.5, 18),
        ((54, 13), (70, 13), (70, 17), (54, 17)),  # the handguard
        magazine(32, 16, 10, 14, lean=3, curve=1.5),
        grip(20, 16, 9, 13, back=3),
        ((2, 9), (18, 9), (18, 16), (2, 17)),  # the stock
    )
    + trigger_guard(29, 16, 4, 4)
    + cuts(rect(20, 9.5, 32, 0.6), rect(40, 10.5, 8, 2.5), rect(56, 15, 12, 0.6), rect(29, 4.5, 12, 0.6), rect(4, 11, 12, 0.6)),
    flash(92, 11.5, 6, 2.6),
)

SG550 = Icon(
    "weapon_sg550",
    solid(
        rect(20, 8, 34, 8), rect(54, 10, 30, 3), rect(77, 6.5, 2, 3.5),  # the receiver, barrel, front sight
        *scope(28, 3.5, 18),
        ((54, 13), (68, 13), (68, 17), (54, 17)),  # the handguard
        thick(((56, 17), (78, 17.5)), 1.1), thick(((56, 18.8), (76, 19.5)), 1.1),  # the bipod, folded forward
        magazine(34, 16, 10, 14, lean=4, curve=2),
        grip(22, 16, 9, 13, back=3),
        ((2, 9), (20, 9), (20, 11), (6, 11), (6, 15.5), (20, 15.5), (20, 17.5), (2, 17.5)),  # the folding skeleton stock
    )
    + trigger_guard(31, 16, 4, 4)
    + cuts(rect(22, 9.5, 30, 0.6), rect(42, 10.5, 8, 2.5), rect(56, 15, 10, 0.6), rect(31, 4.5, 12, 0.6)),
    flash(92, 11.5, 6, 2.6),
)

# Shotguns

M3 = Icon(
    "weapon_m3",
    solid(
        rect(22, 9, 24, 8), rect(46, 9, 40, 3), rect(46, 13, 34, 3), rect(82, 7.8, 2, 1.2),  # the receiver, barrel, tube and bead
        ((52, 12), (66, 12), (67, 13), (67, 18), (66, 19), (52, 19), (51, 18), (51, 13)),  # the forend
        ((2, 10), (22, 10), (22, 17), (12, 24), (2, 22)),  # the stock
    )
    + guard(((26, 17), (34, 17), (33, 20.5), (29, 22), (26, 20.5)), ((27.5, 18.2), (32.5, 18.2), (31.8, 20), (29, 21), (27, 20)),
            ((29.5, 18.2), (30, 20.3)))
    + serrations(54, 13, 5, 2.6, h=5)
    + cuts(rect(24, 12.6, 22, 0.6), rect(30, 10, 8, 1.6), rect(4, 12, 14, 0.6)),
    flash(92, 10.5, 6, 2.6),
)

XM1014 = Icon(
    "weapon_xm1014",
    solid(
        rect(20, 8, 26, 9), rect(46, 9, 40, 3), rect(46, 13, 36, 3), rect(82, 7.8, 2, 1.2),  # the receiver, barrel, tube and bead
        rect(50, 12.5, 16, 5.5),  # the forend
        grip(22, 17, 8, 11, back=3),
        ((2, 9), (20, 9), (20, 16), (8, 17), (2, 20)),  # the stock, its pistol grip below
    )
    + trigger_guard(30, 17, 6, 4.5)
    + cuts(rect(22, 11.6, 24, 0.6), rect(34, 9.5, 8, 1.6), rect(52, 14.5, 12, 0.6), rect(4, 11, 14, 0.6), rect(4, 14, 14, 0.6)),
    flash(92, 10.5, 6, 2.6),
)

# Drawn level, then rising toward the victim as the crowbar does.
KNIFE = Icon(
    "weapon_knife",
    pose(
        solid(
            ((50, 13), (84, 10), (90, 14), (84, 16.5), (50, 17)),  # the blade
            rect(48, 10, 3, 10), rect(20, 12.5, 28, 5),  # the guard and the handle
        )
        + cuts(rect(52, 13.8, 30, 0.6), rect(24, 12.5, 1, 5), rect(29, 12.5, 1, 5), rect(34, 12.5, 1, 5), rect(39, 12.5, 1, 5)),
        about=(55, 14), at=(50, 16), degrees=18,
    ),
)

# Grenades, each about its middle; an icon throws three, large to small, each tumbling its own
# way, as HL2's frag grenade and TF2's projectile kill icons show theirs.

def thrown(grenade: Tuple[Part, ...], middle: Point) -> Tuple[Part, ...]:
    return (
        pose(grenade, middle, at=(14, 16), scale=0.85, degrees=14)
        + pose(grenade, middle, at=(34, 17.5), scale=0.62, degrees=-12)
        + pose(grenade, middle, at=(50, 19), scale=0.45, degrees=24)
    )


# The HE grenade: an egg of a body, its spoon along its side, a band about its waist.
HE_GRENADE = (
    solid(ellipse(48, 18, 8, 10), rect(44, 6.5, 8, 2.5), rect(46, 4.5, 4, 2), thick(((52, 7), (57, 8.5), (57.5, 20)), 1.6))
    + cuts(rect(40.5, 17.5, 15, 0.8), rect(47.5, 9.5, 1, 17), circle(47, 6, 0.9, 10))
)

# The flashbang and the smoke grenade: canisters, the smoke's the taller and ribbed.
FLASHBANG_GRENADE = (
    solid(rect(42, 7, 12, 20), ellipse(48, 7, 6, 2.5), ellipse(48, 27, 6, 2.5), rect(44, 3, 8, 3),
          thick(((52, 3.5), (56, 5), (56, 18)), 1.4))
    + cuts(rect(42, 13, 12, 0.7), rect(42, 21, 12, 0.7), circle(47, 4.5, 0.9, 10))
)

SMOKE_GRENADE = (
    solid(rect(40, 6, 14, 22), ellipse(47, 6, 7, 2.5), ellipse(47, 28, 7, 2.5), rect(43, 2.5, 8, 3),
          thick(((51, 3), (55, 4.5), (55, 18)), 1.4))
    + cuts(rect(40, 11, 14, 0.7), rect(40, 15, 14, 0.7), rect(40, 19, 14, 0.7), rect(40, 23, 14, 0.7), circle(46, 4, 0.9, 10))
)

# Behind each, one dim stroke of what it does: a jagged ring of blast, a streak of glare, a wisp of smoke.

def jagged(cx: float, cy: float, radius: float, start: float, end: float, teeth: int, depth: float) -> Tuple[Point, ...]:
    """Points along an arc from start to end degrees, every other one pulled in by depth."""
    return tuple(
        (cx + (radius - depth * (i % 2)) * math.cos(math.radians(start + (end - start) * i / (teeth * 2))),
         cy + (radius - depth * (i % 2)) * math.sin(math.radians(start + (end - start) * i / (teeth * 2))))
        for i in range(teeth * 2 + 1)
    )


def wisp(start: Point, end: Point, sway: float, waves: float, count: int = 16) -> Tuple[Point, ...]:
    """A wavering line from start to end, swaying sway units either way over waves half-turns."""
    (x0, y0), (x1, y1) = start, end
    return tuple(
        (x0 + (x1 - x0) * i / count, y0 + (y1 - y0) * i / count + sway * math.sin(math.pi * waves * i / count))
        for i in range(count + 1)
    )


HEGRENADE = Icon("weapon_hegrenade", thrown(HE_GRENADE, (48, 16)), solid(thick(jagged(32, 17, 13.5, 0, 360, 12, 3.5), 1.2)))
FLASHBANG = Icon("weapon_flashbang", thrown(FLASHBANG_GRENADE, (48, 15)),
                 solid(((2, 17), (30, 15), (64, 17), (30, 19))))
SMOKEGRENADE = Icon("weapon_smokegrenade", thrown(SMOKE_GRENADE, (47, 15)),
                    solid(thick(wisp((4, 29), (64, 5), 3.5, 3), 1.6)))

CSS_ICONS = (GLOCK, USP, P228, DEAGLE, ELITE, FIVESEVEN, MAC10, TMP, MP5NAVY, UMP45, P90, GALIL, FAMAS, AK47, M4A1,
             SG552, AUG, M249, SCOUT, AWP, G3SG1, SG550, M3, XM1014, KNIFE, HEGRENADE, FLASHBANG, SMOKEGRENADE)


# Black Mesa's weapons (the Workshop's pack, weapon_bmesa_*), by class: Half-Life's arsenal.

BMESA_CROWBAR = Icon("weapon_bmesa_crowbar", CROWBAR.parts)

BMESA_GLOCK = Icon("weapon_bmesa_glock", glock_parts(squared=True), flash(70, 11.5, 8, 3.5))

# A Colt Python: HL2's revolver's frame under a longer barrel with a vented rib.
PYTHON = Icon(
    "weapon_bmesa_357",
    solid(
        rect(42, 8, 40, 5), rect(42, 6, 40, 2), rect(42, 13, 38, 2.5), rect(79, 4.5, 2, 1.5),  # the barrel, its rib and underlug, the sight
        ((24, 7), (42, 7), (42, 17), (26, 18), (24, 15)),  # the frame
        ((21, 4), (25, 3.5), (28, 8), (24, 9)),  # the hammer
        ((24, 15), (32, 16), (31, 20), (27, 30), (18, 30), (17.5, 27), (21, 20)),  # the grip
    )
    + guard(((32, 16), (40, 16), (39, 21), (35, 22.5), (32, 21)),
            ((33.5, 17.3), (38.5, 17.3), (37.8, 20.2), (35, 21.2), (33.3, 20)),
            ((35.5, 17.3), (36, 20)))
    + cuts(*(rect(45 + i * 5, 6.5, 2.5, 1) for i in range(7)))  # the rib's vents
    + cuts(rect(44, 12.7, 36, 0.6), rect(28.5, 8, 0.7, 9.5), rect(41, 8, 0.7, 9.5), rect(30, 12.4, 10, 0.7),
           circle(25.5, 21, 0.9, 10)),
    flash(90, 10.5, 7, 3),
)

BMESA_MP5 = Icon("weapon_bmesa_mp5", mp5_parts(launcher=True), flash(82, 12, 8, 3.5))

# A SPAS-12: its folding stock over the top, hooked at the back.
SPAS12 = Icon(
    "weapon_bmesa_shotgun",
    solid(
        rect(22, 9, 24, 8), rect(46, 9, 40, 3), rect(46, 12.5, 34, 3.5), rect(82, 7.8, 2, 1.2),  # the receiver, barrel, tube and bead
        rect(46, 7, 24, 2),  # the heat shield
        ((52, 12), (66, 12), (67, 13), (67, 18), (66, 19), (52, 19), (51, 18), (51, 13)),  # the forend
        rect(6, 4.5, 40, 2), ((2, 4.5), (6, 4.5), (6, 12), (2, 12)), rect(6, 10, 4, 2),  # the stock, folded over
        grip(24, 17, 8, 11, back=3),
    )
    + trigger_guard(32, 17, 6, 4.5)
    + serrations(48, 7.3, 6, 3.6, w=1.4, h=1.4) + serrations(54, 12.5, 5, 2.6, h=5)
    + cuts(rect(24, 12.6, 22, 0.6), rect(30, 10, 8, 1.6)),
    flash(92, 10.5, 6, 2.6),
)

# Half-Life's scoped crossbow: a stock, a sight on top, its limbs bowed back.
BMESA_CROSSBOW = Icon(
    "weapon_bmesa_crossbow",
    solid(
        ((2, 12), (10, 10.5), (30, 11), (30, 17.5), (10, 17.5), (2, 20)),  # the stock
        rect(30, 11, 40, 5),  # the rail
        grip(28, 17.5, 7, 9, back=3), rect(40, 16, 12, 3.5),  # the grip and the foregrip
        *scope(32, 4.5, 20, tall=3.2, down_to=11),
        thick(((70, 13), (72, 9), (71, 5), (67, 2)), 2), thick(((70, 15), (72, 19), (71, 23), (67, 26)), 2),  # the limbs
        thick(((67, 2), (58, 13.5)), 0.6), thick(((58, 14.5), (67, 26)), 0.6),  # the string
        rect(40, 13, 48, 1.2), ((88, 12.2), (92, 13.6), (88, 15)),  # the bolt
    )
    + cuts(rect(35, 5.5, 14, 0.6), rect(32, 13.8, 6, 0.6), rect(42, 17.6, 8, 0.6)),
)

# Half-Life's RPG: a wide-mouthed tube, its laser sight box on top.
BMESA_RPG = Icon(
    "weapon_bmesa_rpg",
    solid(
        rect(10, 9.5, 66, 5.5), ((76, 8), (84, 5.5), (84, 18.5), (76, 16.5)), ((2, 7.5), (10, 9.5), (10, 15), (2, 17)),  # the tube, its cone
        rect(28, 5, 12, 4.5), rect(40, 6.5, 4, 1.5),  # the laser sight box and its lens
        grip(32, 15, 7, 10, back=3), rect(50, 15, 4, 8), rect(58, 15, 12, 4),  # the grip, the rear grip, the shoulder rest
    )
    + cuts(circle(68, 17, 1, 10), rect(30, 6.5, 3, 1.5), rect(12, 12, 62, 0.6), rect(78, 8.5, 0.7, 7.5)),
    flash(90, 12, 6, 3),
)

# The tau cannon: a bulky body, its coiled barrel toward the victim, its spent crystals' glow at the mouth.
TAU = Icon(
    "weapon_bmesa_tau",
    solid(
        ((14, 8), (50, 8), (54, 11), (54, 19), (50, 22), (14, 22), (10, 19), (10, 11)),  # the body
        rect(54, 11, 26, 8), rect(80, 13, 6, 4),  # the coil and the tip
        rect(20, 5, 24, 3), ((18, 5), (20, 5), (20, 8), (18, 8)),  # the tank on top
        grip(22, 22, 10, 8, back=3), rect(40, 22, 8, 5),  # the grip and foregrip
    )
    + serrations(56, 11, 6, 4, w=1.2, h=8)
    + cuts(circle(22, 15, 3.5, 20), rect(30, 14.5, 20, 0.7), rect(22, 6.2, 20, 0.6))
    + solid(circle(22, 15, 2, 16)),
    flash(92, 15, 7, 3, 8),
)

# The gluon gun: a boxy emitter, its hose back to the pack, its beam a ray.
GLUON = Icon(
    "weapon_bmesa_gluon",
    solid(
        ((16, 8), (56, 8), (58, 10), (58, 18), (56, 20), (16, 20)),  # the body
        rect(58, 11, 12, 6), rect(70, 12.5, 4, 3), rect(62, 9.5, 2, 9),  # the nozzle and its ring
        grip(26, 20, 10, 9, back=3), rect(44, 20, 8, 6),
        thick(((16, 12), (8, 12), (4, 16), (4, 24), (8, 30)), 2.2),  # the hose
        rect(30, 5.5, 20, 2.5),  # the sight rail
    )
    + cuts(rect(18, 10, 36, 0.6), rect(20, 13, 10, 4), rect(60, 13.8, 10, 0.6), rect(32, 6.3, 16, 0.6))
    + solid(circle(25, 15, 1.4, 12), circle(28.5, 15, 1.4, 12)),
    solid(rect(74, 13.3, 20, 1.5), circle(92, 14, 3, 16), thick(((76, 11), (80, 12.5)), 0.7), thick(((78, 17.5), (84, 16)), 0.7)),
)


def _hive(cx: float, cy: float) -> Tuple[Point, ...]:
    points = []
    for i in range(40):
        a = 2 * math.pi * i / 40
        r = 1 + 0.09 * math.sin(6 * a) + 0.05 * math.cos(4 * a)
        points.append((cx + 24 * r * math.cos(a), cy + 7.5 * r * math.sin(a)))
    return tuple(points)


# The hivehand: a living gun, its spines along its back, its hornets flying out.
HIVEHAND = Icon(
    "weapon_bmesa_hivehand",
    solid(
        _hive(40, 15),
        ((26, 9), (30, 3), (33, 9)), ((36, 8), (40, 2), (44, 8)), ((47, 8.5), (51, 3.5), (54, 9)),  # the spines
        ((34, 21), (46, 21), (42, 29), (36, 29)),  # where the hand goes
    )
    + cuts(ellipse(58, 15, 3, 2.5), thick(((22, 13), (30, 11), (40, 12), (50, 11)), 0.7), circle(36, 24, 1.2, 10),
           circle(42, 24, 1.2, 10))
    + solid(ellipse(58, 15, 1.6, 1.2)),
    solid(
        ellipse(70, 11, 2.4, 1.4), thick(((64, 9), (67.5, 10.5)), 0.6), thick(((72, 9.5), (76, 11)), 0.6),
        ellipse(80, 17, 2.4, 1.4), thick(((74, 15), (77.5, 16.5)), 0.6), thick(((82, 15.5), (86, 17)), 0.6),
        ellipse(72, 22, 2.4, 1.4), thick(((66, 20), (69.5, 21.5)), 0.6), thick(((74, 20.5), (78, 22)), 0.6),
    ),
)

# An MK2 pineapple grenade about its middle: segmented, its spoon along its side.
PINEAPPLE = (
    solid(ellipse(44, 18, 7, 9.5), rect(41, 6.5, 6, 3), rect(42, 4.5, 4, 2), thick(((47, 7), (51.5, 8.5), (52, 20)), 1.6))
    + cuts(rect(37, 14, 14, 0.8), rect(37, 18, 14, 0.8), rect(37.5, 22, 13, 0.8), rect(40.5, 9.5, 0.8, 17), rect(44, 9, 0.8, 18),
           rect(47.5, 9.5, 0.8, 17), circle(43, 6, 0.9, 10))
)
PINEAPPLE_MIDDLE = (44, 17)

BMESA_FRAG = Icon(
    "weapon_bmesa_frag",
    pose(PINEAPPLE, PINEAPPLE_MIDDLE, at=(16, 16), scale=0.95, degrees=16)
    + pose(PINEAPPLE, PINEAPPLE_MIDDLE, at=(36, 17), scale=0.68, degrees=-14)
    + pose(PINEAPPLE, PINEAPPLE_MIDDLE, at=(50, 19), scale=0.48, degrees=28),
)

# A satchel charge and the detonator that sets it off.
SATCHEL = Icon(
    "weapon_bmesa_satchel",
    solid(
        ((18, 12), (46, 12), (48, 14), (48, 26), (46, 28), (18, 28), (16, 26), (16, 14)),  # the bag
        thick(((20, 12), (24, 5), (40, 5), (44, 12)), 1.6),  # the strap
        rect(58, 12, 12, 14), thick(((64, 12), (64, 7)), 1.2), circle(64, 7, 1.3, 10),  # the detonator and its antenna
    )
    + cuts(rect(16.8, 17.5, 30.4, 0.7), rect(30, 12, 4, 5.5), rect(22, 21, 20, 0.6), rect(22, 24, 20, 0.6),
           circle(64, 22, 1.6, 12), rect(60, 14, 8, 3)),
    solid(thick(arc(64, 7, 4, 220, 320, 15), 0.7), thick(arc(64, 7, 6.5, 225, 315, 15), 0.7)),
)

# A tripmine: on the wall to the right, its beam reaching back across the icon.
TRIPMINE = Icon(
    "weapon_bmesa_tripmine",
    solid(rect(82, 2, 6, 28), rect(72, 11, 10, 10), rect(70, 14.5, 2, 3))
    + cuts(rect(82, 9, 6, 0.6), rect(82, 16, 6, 0.6), rect(82, 23, 6, 0.6), rect(85, 2, 0.6, 7), rect(84, 16.6, 0.6, 6.4),
           rect(73.5, 12.5, 7, 1.5), circle(77, 17.5, 1.8, 12)),
    solid(rect(6, 15.6, 64, 0.8), circle(6, 16, 1.4, 10)),
)

# A snark: a hopping bite with legs, its mouth open toward the victim.
SNARK = Icon(
    "weapon_bmesa_snark",
    solid(
        ellipse(40, 17, 11, 7.5), ((48, 11), (60, 9), (58, 15), (50, 16)), ((49, 17), (59, 20), (57, 23), (49, 20)),  # the body and the jaws
        ((44, 10), (47, 4), (50, 11)),  # the eye stalk
        thick(((33, 23), (30, 28), (26, 30)), 1.8), thick(((39, 24), (38, 29), (34, 31)), 1.8), thick(((45, 23), (47, 28), (51, 30)), 1.8),
        thick(((30, 15), (24, 11), (20, 12)), 1.6),  # the tail
    )
    + cuts(circle(47, 7, 1.1, 10), ((52, 12), (54, 12), (53, 14)), ((55.5, 11.2), (57.5, 11), (56.5, 13.2)),
           ((52, 19), (54, 19.5), (52.5, 17.5)), ellipse(38, 17, 5, 2.5)),
    solid(thick(((62, 8), (70, 6)), 0.8), thick(((64, 14), (72, 14)), 0.8), thick(((62, 20), (70, 22)), 0.8)),
)

BMESA_ICONS = (BMESA_CROWBAR, BMESA_GLOCK, PYTHON, BMESA_MP5, SPAS12, BMESA_CROSSBOW, BMESA_RPG, TAU, GLUON, HIVEHAND,
               BMESA_FRAG, SATCHEL, TRIPMINE, SNARK)

# Each sheet: its name's prefix, and the icons on it.
SHEETS_BY_GAME = (("hl2", HL2_ICONS), ("css", CSS_ICONS), ("bmesa", BMESA_ICONS))


# The sheet

def layout(icons: Sequence[Icon], sheet_wide: int) -> Tuple[Cell, ...]:
    """Each icon's cell, its own width and a cell tall, left to right then down."""
    cells, x, y = [], 0, 0
    for icon in icons:
        left, top, right, bottom = icon.bounds()
        if top < 0 or bottom > UNIT_TALL:
            raise ArtError(f"{icon.name} reaches outside its cell's {UNIT_TALL} units: {top}..{bottom}")
        w = math.ceil((right - left) * SCALE) + MARGIN * 2
        if w > sheet_wide:
            raise ArtError(f"{icon.name} is {w} pixels wide, more than the sheet's {sheet_wide}")
        if x + w > sheet_wide:
            x, y = 0, y + CELL_TALL
        cells.append(Cell(icon, x, y, w, CELL_TALL, MARGIN))
        x += w
    return tuple(cells)


def sheet_tall(cells: Sequence[Cell]) -> int:
    """The sheet's height: its rows, to the next power of two."""
    rows = max(c.y + c.h for c in cells)
    return 1 << max(0, rows - 1).bit_length()


def mod_textures(cells: Sequence[Cell], sheet: str, negative: str) -> str:
    """The cells as TF2's scripts/mod_textures.txt gives its kill icons."""
    lines = ['"sandcastle/kill_icons"', "{", "\tTextureData", "\t{"]
    for c in cells:
        lines += [
            f'\t\t"{c.icon.name}"', "\t\t{",
            f'\t\t\t"dfile"\t"{sheet}"', f'\t\t\t"dnegfile"\t"{negative}"',
            f'\t\t\t"x"\t"{c.x}"', f'\t\t\t"y"\t"{c.y}"', f'\t\t\t"width"\t"{c.w}"', f'\t\t\t"height"\t"{c.h}"',
            "\t\t}",
        ]
    return "\n".join(lines + ["\t}", "}", ""])


def commands(cells: Sequence[Cell], color: str) -> list:
    """photocraft-cli run's arguments drawing every cell in color."""
    args = []

    def shape(name: str, parts: Sequence[Part], cell: Cell) -> None:
        path = {
            "fillRule": "nonzero",
            "subpaths": [
                {"closed": True, "op": p.op, "knots": [[round(v, 3) for v in cell.place(k)] for k in p.knots]}
                for p in parts
            ],
        }
        args.extend(["--cmd", "shape.create", "--params",
                     json.dumps({"kind": "path", "path": path, "fill": color, "stroke": None, "name": name})])

    for c in cells:
        if c.icon.flash:  # behind the weapon
            shape(f"{c.icon.name} flash", c.icon.flash, c)
            args.extend(["--cmd", "layer.setProps", "--params", json.dumps({"opacity": FLASH_OPACITY})])
        shape(c.icon.name, c.icon.parts, c)
        args.extend(["--cmd", "layer.layerStyle.innerShadow", "--params", json.dumps(
            {"color": "#000000", "opacity": 30, "angle": 120, "distance": 1, "choke": 0, "size": 2})])
    return args


def fingerprint(cells: Sequence[Cell]) -> str:
    """Eight hex digits that change with anything drawn on a sheet."""
    drawn = json.dumps([SHEET_WIDE, sheet_tall(cells), commands(cells, CREAM), commands(cells, DARK)])
    return hashlib.sha1(drawn.encode()).hexdigest()[:8]


LUA_HEADER = """-- Sandcastle's kill icon sheets' layout, in TF2's scripts/mod_textures.txt
-- format (includes/kill_icons.lua parses it; cl_kill_feed.lua draws them):
-- HL2's, CS:S's and Black Mesa's weapons, a sheet a game.
-- Written by .workbench/bin/kill_icons_art.py: edit the designs there.
local Sheet = {}

"""


def lua_module(text: str) -> str:
    """The layout as a Sandcastle library whose TEXT is the text, verbatim."""
    if "]==]" in text:
        raise ArtError("the layout holds the long string's closing bracket")
    return LUA_HEADER + "Sheet.TEXT = [==[\n" + text + "]==]\n\nreturn Sheet\n"


def draw(cells: Sequence[Cell], color: str, master: Path, sheet: Path) -> None:
    new = {"width": SHEET_WIDE, "height": sheet_tall(cells), "background": "transparent", "name": master.stem}
    subprocess.run(["photocraft-cli", "run", "--new", json.dumps(new), *commands(cells, color), "--out", str(master)],
                   check=True, stdout=subprocess.DEVNULL)
    subprocess.run(["photocraft-cli", "convert", str(master), str(sheet)], check=True, stdout=subprocess.DEVNULL)


def main() -> int:
    names = [icon.name for _, icons in SHEETS_BY_GAME for icon in icons]
    if len(set(names)) != len(names):
        raise ArtError("two icons share a name: " + ", ".join(sorted(n for n in set(names) if names.count(n) > 1)))
    for path in (SHEETS, MASTERS):
        path.mkdir(parents=True, exist_ok=True)
    keep, texts, written = set(), [], []
    for game, icons in SHEETS_BY_GAME:
        cells = layout(icons, SHEET_WIDE)
        name = f"{game}_{fingerprint(cells)}"
        sheet, negative = SHEETS / f"{name}.png", SHEETS / f"{name}_neg.png"
        keep.update((sheet, negative))
        draw(cells, CREAM, MASTERS / f"{game}.pcraft", sheet)
        draw(cells, DARK, MASTERS / f"{game}_neg.pcraft", negative)
        material = f"sandcastle/kill_icons/{name}"
        texts.append(mod_textures(cells, f"{material}.png", f"{material}_neg.png"))
        written += [sheet, negative]
    for old in SHEETS.glob("*.png"):
        if old not in keep:
            old.unlink()
    LAYOUT.write_text(lua_module("\n".join(texts)))
    for path in written + [LAYOUT]:
        print(path.relative_to(ROOT))
    return 0


if __name__ == "__main__":
    sys.exit(main())
