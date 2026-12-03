#!/usr/bin/env python3
"""Writes dev_nb2_lake.vmf, NextBot2's locomotion test map, for vbsp-build's vbsp (no Hammer):
a lake at the centre, each scenario on a shore, laid out for the dev workbench's test kit (an
info_test_case each, with its info_test_playerstart, info_test_waypoint chain, trigger_multiple
objectives and goal, and logic_relays where a case changes the map).

  case_swim            in by the west ramp, across the lake, out by the east (the water an objective)
  case_ladder_crouch   a ladder up the north plateau reached under a 48-high overhang
  case_ladder_jump     a ladder whose foot is 72 up: jumped onto
  case_ladder_swim     a ladder out of the lake, climbed from the water onto the shore
  case_sprint          a walkway 128 up, gaps of 96, 128 and 160 (the ground below fails it)
  case_corners         a 96-wide serpentine of tight turns, pillars at its bends
  case_pillar          a corridor with a pillar in it, 40 clear either side: the bench meshes it
                       as west, east and the pillar's top alone, so the way past is round it
  case_crouchjump      a corridor whose 64-high func_brush starts disabled (so the nav mesh is
                       made without it) and is enabled as the case starts: crouch-jumped over

    python3 dev_nb2_lake_map.py OUT.vmf
"""
import sys

DEV = "DEV/DEV_MEASUREGENERIC01B"
WALL = "DEV/DEV_MEASUREWALL01A"
WATER = "SWAMP/WATER/WATER_SWAMP"
LADDER = "TOOLS/TOOLSINVISIBLELADDER"
TRIGGER = "TOOLS/TOOLSTRIGGER"
NODRAW = "TOOLS/TOOLSNODRAW"

SIZE, HEIGHT = 4096, 768
LAKE = (1280, 2816)          # x and y, square
LAKE_BOTTOM, WATER_TOP = -320, -32
OBSTACLE = 64                # the crouch-jump's height


class Ids:
    def __init__(self): self.n = 1

    def __call__(self):
        self.n += 1
        return self.n


ids = Ids()


def sub(a, b): return (a[0] - b[0], a[1] - b[1], a[2] - b[2])
def cross(a, b): return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])
def dot(a, b): return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def solid(vertices, faces, material):
    """A convex brush from its vertices and three vertex indices a face; each plane ordered so
    (p1 - p0) x (p2 - p0) points into the brush, as Hammer writes them."""
    centre = tuple(sum(v[i] for v in vertices) / len(vertices) for i in range(3))
    sides = []
    for face in faces:
        p0, p1, p2 = (vertices[i] for i in face)
        if dot(cross(sub(p1, p0), sub(p2, p0)), sub(centre, p0)) < 0:
            p1, p2 = p2, p1
        normal = cross(sub(p1, p0), sub(p2, p0))
        axis = max(range(3), key=lambda i: abs(normal[i]))
        u, v = {0: ("[0 1 0 0]", "[0 0 -1 0]"), 1: ("[1 0 0 0]", "[0 0 -1 0]"), 2: ("[1 0 0 0]", "[0 -1 0 0]")}[axis]
        plane = " ".join("(%g %g %g)" % p for p in (p0, p1, p2))
        sides.append(f'\t\tside\n\t\t{{\n\t\t\t"id" "{ids()}"\n\t\t\t"plane" "{plane}"\n\t\t\t"material" "{material}"\n'
                     f'\t\t\t"uaxis" "{u} 0.25"\n\t\t\t"vaxis" "{v} 0.25"\n\t\t\t"rotation" "0"\n'
                     f'\t\t\t"lightmapscale" "16"\n\t\t\t"smoothing_groups" "0"\n\t\t}}\n')
    return f'\tsolid\n\t{{\n\t\t"id" "{ids()}"\n' + "".join(sides) + "\t}\n"


def box(mins, maxs, material=DEV):
    (x0, y0, z0), (x1, y1, z1) = mins, maxs
    v = [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0), (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)]
    return solid(v, [(0, 1, 2), (4, 5, 6), (0, 1, 5), (3, 2, 6), (0, 3, 7), (1, 2, 6)], material)


def ramp(x0, x1, y0, y1, z0, rise, material=DEV):
    """A wedge over x0..x1 from z0, rising by `rise` toward x1 (toward x0 when rise < 0)."""
    hi, lo, h = (x1, x0, rise) if rise > 0 else (x0, x1, -rise)
    v = [(lo, y0, z0), (hi, y0, z0), (hi, y0, z0 + h), (lo, y1, z0), (hi, y1, z0), (hi, y1, z0 + h)]
    return solid(v, [(0, 1, 4), (1, 4, 5), (0, 2, 5), (0, 1, 2), (3, 4, 5)], material)


def keyvalues(classname, keys):
    body = f'\t"id" "{ids()}"\n\t"classname" "{classname}"\n'
    for key, value in keys.items():
        body += f'\t"{key}" "{value}"\n'
    return body


def connections(outputs):
    """outputs: (output, "target,input,parameter,delay,times")."""
    if not outputs:
        return ""
    return "\tconnections\n\t{\n" + "".join(f'\t\t"{o}" "{t}"\n' for o, t in outputs) + "\t}\n"


def point(classname, origin, outputs=(), **keys):
    keys = {"origin": "%g %g %g" % origin, **keys}
    return "entity\n{\n" + keyvalues(classname, keys) + connections(outputs) + "}\n"


def brushes(classname, solids, outputs=(), **keys):
    return "entity\n{\n" + keyvalues(classname, keys) + "".join(solids) + connections(outputs) + "}\n"


def trigger(name, mins, maxs, outputs):
    """A trigger_multiple anything touches (spawnflags 64): the case it feeds asks whose touch."""
    return brushes("trigger_multiple", [box(mins, maxs, TRIGGER)], outputs, targetname=name, spawnflags="64",
                   wait="0.2", StartDisabled="0")


class Case:
    """One info_test_case with its start, waypoints, triggers and relays."""

    def __init__(self, name, title, start, angle, waypoints, timeout=60):
        self.name, self.out = name, []
        self.out.append(point("info_test_playerstart", start, targetname=f"{name}_start", angles=f"0 {angle} 0",
                              **{"class": "nb2_case_walker"}))
        names = [f"{name}_wp{i}" for i in range(len(waypoints))]
        for i, at in enumerate(waypoints):
            keys = {"targetname": names[i]}
            if i + 1 < len(names):
                keys["next"] = names[i + 1]
            self.out.append(point("info_test_waypoint", at, **keys))
        self.case_keys = dict(targetname=name, title=title, start=f"{name}_start", waypoint=names[0],
                              timeout=str(timeout))
        self.case_outputs = []

    def objective(self, label, mins, maxs):
        self.out.append(trigger(f"{self.name}_{label}", mins, maxs,
                                [("OnStartTouch", f"{self.name},Objective,{label},0,-1")]))

    def goal(self, mins, maxs):
        self.out.append(trigger(f"{self.name}_goal", mins, maxs, [("OnStartTouch", f"{self.name},Pass,,0,-1")]))

    def fail(self, label, mins, maxs):
        self.out.append(trigger(f"{self.name}_{label}", mins, maxs, [("OnStartTouch", f"{self.name},Fail,{label},0,-1")]))

    def on_start(self, relay, outputs):
        """A logic_relay the case's OnStart triggers, firing outputs (its OnTrigger's)."""
        self.case_outputs.append(("OnStart", f"{relay},Trigger,,0,-1"))
        self.out.append(point("logic_relay", (64, 64, 96), [("OnTrigger", o) for o in outputs], targetname=relay))

    def entities(self, at):
        return "".join(self.out) + point("info_test_case", at, self.case_outputs, **self.case_keys)


def world():
    s = []
    lo, hi = LAKE
    # the shell
    s.append(box((-16, -16, LAKE_BOTTOM - 16), (SIZE + 16, SIZE + 16, LAKE_BOTTOM), NODRAW))
    s.append(box((-16, -16, HEIGHT), (SIZE + 16, SIZE + 16, HEIGHT + 16)))
    s.append(box((-16, -16, LAKE_BOTTOM), (0, SIZE + 16, HEIGHT), WALL))
    s.append(box((SIZE, -16, LAKE_BOTTOM), (SIZE + 16, SIZE + 16, HEIGHT), WALL))
    s.append(box((0, -16, LAKE_BOTTOM), (SIZE, 0, HEIGHT), WALL))
    s.append(box((0, SIZE, LAKE_BOTTOM), (SIZE, SIZE + 16, HEIGHT), WALL))
    # the ground around the lake, solid from the lake's bottom up to 0
    s.append(box((0, 0, LAKE_BOTTOM), (SIZE, lo, 0)))
    s.append(box((0, hi, LAKE_BOTTOM), (SIZE, SIZE, 0)))
    s.append(box((0, lo, LAKE_BOTTOM), (lo, hi, 0)))
    s.append(box((hi, lo, LAKE_BOTTOM), (SIZE, hi, 0)))
    # the lake: water to WATER_TOP (a world brush: water is the world's)
    s.append(box((lo, lo, LAKE_BOTTOM), (hi, hi, WATER_TOP), WATER))
    # the ramps in and out: down from the west shore, up to the east
    s.append(ramp(lo, lo + 512, 1920, 2176, LAKE_BOTTOM, -(0 - LAKE_BOTTOM)))
    s.append(ramp(hi - 512, hi, 1920, 2176, LAKE_BOTTOM, 0 - LAKE_BOTTOM))
    # the north plateau, its overhang and its three ladders: ladder-contents world brushes, which
    # bodies climb; GMod's nav generator builds no nav ladder from them, nor from func_simpleladder
    # (its server names the class but spawns none): NextBot2 does, from the marks in entities()
    s.append(box((1600, 3200, 0), (2400, 3600, 256)))
    s.append(box((1640, 3072, 48), (1760, 3200, 64)))                  # the overhang: 48 under it
    s.append(box((1680, 3184, 0), (1720, 3200, 256), LADDER))         # ladder_crouch
    s.append(box((1980, 3184, 72), (2020, 3200, 256), LADDER))        # ladder_jump: its foot 72 up
    s.append(box((2380, hi - 16, LAKE_BOTTOM), (2420, hi, 0), LADDER))  # ladder_swim, on the lake's north wall
    # the south walkway: up a ramp, four platforms 128 up with gaps of 96, 128 and 160, down a ramp
    y0, y1 = 320, 576
    s.append(ramp(512, 768, y0, y1, 0, 128))
    for x0, x1 in ((768, 1280), (1376, 1888), (2016, 2528), (2688, 3200)):
        s.append(box((x0, y0, 0), (x1, y1, 128)))
    s.append(ramp(3200, 3456, y0, y1, 0, -128))
    # the east serpentine: walls across it, a 96 gap at alternate ends, pillars at bends
    x0, x1 = 3072, 3840
    s.append(box((x0 - 16, 1408, 0), (x0, 2688, 128), WALL))
    s.append(box((x1, 1408, 0), (x1 + 16, 2688, 128), WALL))
    for k in range(1, 10):
        y = 1408 + k * 128
        if k % 2:
            s.append(box((x0, y - 8, 0), (x1 - 96, y + 8, 128), WALL))
            s.append(box((x1 - 96 - 48, y + 40, 0), (x1 - 96 - 16, y + 72, 128), WALL))
        else:
            s.append(box((x0 + 96, y - 8, 0), (x1, y + 8, 128), WALL))
            s.append(box((x0 + 96 + 16, y + 40, 0), (x0 + 96 + 48, y + 72, 128), WALL))
    # the pillar's corridor (case_pillar): 112 wide, a 32-square pillar 128 high in its middle
    s.append(box((448, 2384, 0), (1088, 2400, 128), WALL))
    s.append(box((448, 2512, 0), (1088, 2528, 128), WALL))
    s.append(box((752, 2440, 0), (784, 2472, 128), WALL))
    # the west corridor, walled, the crouch-jump's obstacle (an entity: see entities)
    s.append(box((128, 1536, 0), (1152, 1552, 192), WALL))
    s.append(box((128, 1680, 0), (1152, 1696, 192), WALL))
    return ('world\n{\n\t"id" "1"\n\t"mapversion" "1"\n\t"classname" "worldspawn"\n'
            '\t"skyname" "sky_day01_01"\n\t"maxpropscreenwidth" "-1"\n' + "".join(s) + "}\n")


def entities():
    lo, hi = LAKE
    out = []
    for at in ((256, 256, 8), (1024, 3800, 8), (3500, 3500, 8), (256, 2400, 8)):
        out.append(point("info_player_start", at, angles="0 0 0"))
    out.append(point("info_annotator", (64, 64, 64), targetname="annotator"))
    out.append(point("light", (2048, 2048, 700), _light="255 255 255 800"))
    # a func_simpleladder over each ladder brush: NextBot2 builds its nav ladder from it (GMod's
    # generator builds none), climbed from -y, toward the lake
    for mins, maxs in (((1680, 3184, 0), (1720, 3200, 256)), ((1980, 3184, 72), (2020, 3200, 256)),
                       ((2380, hi - 16, LAKE_BOTTOM), (2420, hi, 0))):
        out.append(brushes("func_simpleladder", [box(mins, maxs, TRIGGER)], Open="-1"))

    swim = Case("case_swim", "Swim the lake", (1024, 2048, 8), 0,
                [(1400, 2048, -160), (2048, 2048, -200), (2700, 2048, -160), (3000, 2048, 8)])
    swim.objective("in_water", (lo + 512, lo, LAKE_BOTTOM), (hi - 512, hi, WATER_TOP))
    swim.goal((2944, 1920, 0), (3200, 2176, 96))
    out.append(swim.entities((1024, 2000, 64)))

    crouch = Case("case_ladder_crouch", "A ladder reached under an overhang", (1700, 2900, 8), 90,
                  [(1700, 3120, 8), (1700, 3300, 264)])
    crouch.objective("under", (1640, 3072, 0), (1760, 3184, 48))
    crouch.goal((1640, 3220, 256), (1760, 3340, 352))
    out.append(crouch.entities((1700, 2950, 64)))

    jump = Case("case_ladder_jump", "A ladder whose foot is 72 up", (2000, 2900, 8), 90,
                [(2000, 3150, 8), (2000, 3300, 264)])
    jump.objective("on_ladder", (1960, 3160, 80), (2040, 3200, 240))
    jump.goal((1940, 3220, 256), (2060, 3340, 352))
    out.append(jump.entities((2000, 2950, 64)))

    swimup = Case("case_ladder_swim", "A ladder out of the lake", (2400, 2600, WATER_TOP - 40), 90,
                  # its first point on the lake's bed at the ladder's foot: a point in open water
                  # (200 over the bed) has no nav area near enough for a path to end at
                  [(2400, hi - 40, LAKE_BOTTOM + 8), (2400, 2900, 8)])
    swimup.objective("on_ladder", (2360, hi - 56, -280), (2440, hi, -16))
    swimup.goal((2320, 2860, 0), (2480, 2980, 96))
    out.append(swimup.entities((2400, 2650, 64)))

    sprint = Case("case_sprint", "Sprint jumps over gaps of 96, 128, 160", (384, 448, 8), 0,
                  [(1024, 448, 136), (1632, 448, 136), (2272, 448, 136), (2944, 448, 136), (3600, 448, 8)])
    for i, (x0, x1) in enumerate(((1280, 1376), (1888, 2016), (2528, 2688))):
        sprint.fail(f"fell{i}", (x0, 320, 0), (x1, 576, 48))
    sprint.goal((3520, 320, 0), (3712, 576, 96))
    out.append(sprint.entities((384, 520, 64)))

    corners = Case("case_corners", "A serpentine of tight turns", (3456, 1344, 8), 90,
                   [(3780, 1480, 8), (3130, 1610, 8), (3780, 1740, 8), (3130, 1870, 8), (3780, 2000, 8),
                    (3130, 2130, 8), (3780, 2260, 8), (3130, 2390, 8), (3780, 2520, 8), (3456, 2750, 8)],
                   timeout=180)  # ten legs at about 8 s each (the first run: 60 s was too short)
    corners.goal((3072, 2720, 0), (3840, 2816, 96))
    out.append(corners.entities((3456, 1300, 64)))

    pillar = Case("case_pillar", "A pillar the mesh joins only over its top, gone round", (480, 2456, 8), 0,
                  [(1040, 2456, 8)])
    pillar.goal((992, 2400, 0), (1088, 2512, 96))
    out.append(pillar.entities((480, 2420, 64)))

    cj = Case("case_crouchjump", "An obstacle the nav mesh does not know, crouch-jumped", (256, 1616, 8), 0,
              [(1024, 1616, 8)])
    out.append(brushes("func_brush", [box((640, 1552, 0), (672, 1680, OBSTACLE), WALL)],
                       targetname="case_crouchjump_obstacle", StartDisabled="1", Solidity="0", spawnflags="2"))
    cj.on_start("case_crouchjump_relay", ["case_crouchjump_obstacle,Enable,,0,-1"])
    cj.objective("over", (672, 1552, 0), (704, 1680, 128))
    cj.goal((960, 1552, 0), (1152, 1680, 96))
    out.append(cj.entities((256, 1580, 64)))
    return "".join(out)


def main():
    vmf = ('versioninfo\n{\n\t"editorversion" "400"\n\t"editorbuild" "0"\n\t"mapversion" "1"\n'
           '\t"formatversion" "100"\n\t"prefab" "0"\n}\n') + world() + entities()
    with open(sys.argv[1], "w") as f:
        f.write(vmf)
    print(sys.argv[1])


if __name__ == "__main__":
    main()
