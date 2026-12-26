"""The areas of the town map: the builder's one list (core/town.lua Town.AREAS is the game's). A new area = a new row.

  key, name   the file's name and what a player calls it
  map, ard    the area file and its places (entries, exits) in the PC version; also where they lie in the work folder, from a disc too
  ps2_map, ps2_ard   their names on the PS2 disc
  on          the numbers of the groups that are there in free play, beside 0 = always (DATA: BAR type 5, flags bits 8 to 15; the story scripts' mask has
              one bit for each). The others are barriers for fights of the story and marks under the ground
              Free play has one rule: tools/town/freeplay.py
  doors       the entries one comes in by (DATA .ard: number 0 to 2 belong to the three exits; the higher ones are the story's)
  moving      the same numbers for the things that move (arena/bgobj.py places; EXE: the one mask is for both). DATA .ard: the programs of
              free play have 1 and 2 on, in both areas (tt04: all but one); most fights and scenes of the story have them off
  later       True = not yet: no player can enter it, so no player's build fetches, makes or carries it. The user decides when an area opens
  shared      areas beside it whose passage KH2 built into both files: one can walk through there (passage.py). In one of the two rows
  tram        (the object's name, the list of the .ard that has it, the number of its sounds): an object that drives round the area (tram.py). In the fight program of the
              step KH2's story ends on (DATA 00progress, .ard "btl"; the test reads it)
  gaps        for each of `shared`: how many slits beside that passage KH2 left open, because nobody ever came so far; a wall of ours closes them (gaps.py)
  seen        those of `shared` where the seam is chosen by all one sees round about in the passage, and small steps in it are closed (seam.py). Station Heights and the Plaza have the
              same light only on a few triangles there, hardly any of them in the street (DATA). At
              Sunset Hill the Hill's own file has only see-through pieces for the ground on the Terrace's side: with the disc's pictures one sees the meadow through them. Not to Sunset
              Station: what gets like KH2 from one side gets unlike it from the other (looked at 2026-12-25)
  mixed       those of `shared` in whose passage the two files have nowhere the same light: round the seam it goes over from one to the other (seam.py; ours, our notes D-TOWN-18)

AREAS = the rows this build works with: those that are open. With the environment variable DEV = 1 (developers; Setup does not know it) all of them.
ALL = every row; the lists of files name them all.
"""
import os
from collections import namedtuple


class Area(namedtuple("Area", "key name map ard ps2_map ps2_ard on doors moving later shared tram gaps mixed seen", defaults=((), False, (), (), (), (), ()))):
    __slots__ = ()

    @property
    def number(self):
        """as KH2's exits name it"""
        return int(self.key[2:])

    def hd(self, n):
        """the PC's own bigger picture number n: counted through all picture parts of the area file, in their order (kh2map.files)"""
        return self.map.replace("/original/", "/remastered/") + "/-%d.dds" % n

    def telop(self):
        """the PC's picture of its name, in English: KH2's small file and the large picture that belongs to it (plate.py)"""
        bar = self.map.replace("/map/", "/map/us/").replace(".map", ".bar")
        return bar, bar.replace("/original/", "/remastered/") + "/US_%s_bar0.dds" % self.key

    def obj(self, ending, kind="original"):
        """a file of its tram; its bigger pictures and sounds on the PC lie in a folder of that name (remastered)"""
        return "%s/%s/obj/%s%s" % (self.map.split("/")[0], kind, self.tram[0], ending)

    def more(self):
        """[(name, name on the disc | None)] of the tram's files; its bigger pictures are counted by mklist.py"""
        if not self.tram:
            return []
        return [(self.obj(".mdlx"), "KH2/obj/%s.mdlx" % self.tram[0]), (self.obj(".mset"), "KH2/obj/%s.mset" % self.tram[0]), (self.obj(".a.us"), "KH2/obj/%s.a.fm" % self.tram[0]), (self.sounds()["pc"], None)]

    def sounds(self):
        return {"own": self.obj(".a.us"), "wave": "kh2_first/original/se/wave0000.wd", "pc": self.obj(".a.us", "remastered") + "/se/obj/se%03d" % self.tram[2]}

    def owns(self, rel):
        return rel in (self.map, self.ard, *self.telop()) or rel.startswith(self.hd(0)[:-len("-0.dds")]) or bool(self.tram) and (
            rel in [n for n, _ in self.more()] or rel.startswith(self.obj(".mdlx/", "remastered")))


def _tt(n, name, package, on, doors, moving, later=False, shared=(), tram=(), gaps=(), mixed=(), seen=()):
    key = "tt%02d" % n
    return Area(key, name, "%s/original/map/%s.map" % (package, key), "%s/original/ard/us/%s.ard" % (package, key),
                "000tt/map/jp/%s.map" % key, "000tt/ard/%s.ard" % key, tuple(on), tuple(doors), tuple(moving), later, tuple("tt%02d" % k for k in shared), tram,
                tuple(gaps), tuple(mixed), tuple(seen))


ALL = {a.key: a for a in (
    _tt(4, "Sandlot", "kh2_first", range(0x1E, 0x2C), range(3), (1, 2)),
    _tt(5, "Sandlot on the day of the Struggle", "kh2_fifth", range(0x1E, 0x30), range(3), (1, 2)),
    _tt(2, "Usual Spot", "kh2_first", (1, 3, 4), (0,), ()),
    _tt(3, "Back Alley", "kh2_first", (1, 2), range(4), (1, 2), shared=(2,), gaps=(1,)),
    # Each area below has a block of its own between two lines with ----. A branch changes only its own block and never those lines: then branches merge without a conflict
    # ---- tt07 ----
    # Free play. 4 = the synthesis shop's signs,
    # with the one picture that moves; 6 = faces that stop neither him nor his Keyblade. Off: 3 and 63 = the days when ways are closed, 5 = one day of the story, 7, 61, 62 = jobs,
    # 15 to 59 = the posters of a job
    _tt(7, "Tram Common", "kh2_first", (1, 2, 4, 6, 8, 9, 10, 11, 12, 13), range(4), (1, 2), shared=(13,), mixed=(13,), tram=("F_TT000", "b_80", 348)),
    # ---- tt13 ----
    # Free play; every program of this area shows the same. No light part: every figure has the first colour
    _tt(13, "Woods", "kh2_first", range(5, 12), range(2), ()),
    # ---- tt14 ----
    # Free play: 1 = the gate open (2, 3 = shut, with its lock), 4 = the window with its curtain (5 = one looks into the room)
    _tt(14, "Old Mansion", "kh2_first", (1, 4, *range(10, 18)), range(2), ()),
    # ---- tt15 ----
    # The area has only group 0, all programs show it. The way to the Dining Room lies in the hall's own long wall, so no wall of its own is marked as closing it: nobody gets
    # past. Behind the garden doors half a sky with its trees; what neither it nor a wall covers is black (picture.py `behind`). Looked at 2026-12-25
    _tt(15, "Mansion Foyer", "kh2_fifth", (), range(4), ()),
    # ---- tt16 ----
    # Free play: 2 and 1 = two ways the small furniture stands (1 only in one scene, program 131); the broken table is there in both. Half a sky behind the windows. Looked at 2026-12-25
    _tt(16, "Mansion Dining Room", "kh2_fifth", (2,), (0,), ()),
    # ---- tt17 ----
    # Free play: 1 = the floor is open and the stairs lead down to the Computer Room's door. 2 = the floor is closed (programs 1 and 2);
    # then the way in from below has no ground: doors (0,) with it. 3 = a mark deep under the ground, in no program. No sky, black behind the lower door. Two pictures
    # with frames, one that slides. Looked at 2026-12-25
    _tt(17, "Mansion Library", "kh2_fifth", (1,), range(2), ()),
    # ---- tt18 ----
    # Free play: 2 to 5; 3 is also the curtain, which hangs still. 2 = the two chairs at the table, 1 = the same drawn back (only programs 132, 133). The way out lies in the
    # room's own long wall. One light in the whole room; a white ball round it is its sky. Looked at 2026-12-25
    _tt(18, "White Room", "kh2_fifth", (2, 3, 4, 5), (0,), (3,)),
    # ---- tt06 ----
    # Free play. 4 = the garage's shutter is down, 6 and 10 = faces that stop nobody, 8 = the
    # letter boxes. Off: 3 = the way to Tram Common is still closed, 5 and 7 = the open garage (a job), 20 to 22 = the jobs' barriers. Exit 5 = exit 4 on the day of the Struggle
    _tt(6, "Station Heights", "kh2_first", (1, 2, 4, 6, 8, 10), range(4), (1, 2), shared=(8,), seen=(8,)),
    # ---- tt08 ----
    # Free play. Off: 3 = the grating before the Underground Concourse, 6 = more of the far town (scenes only),
    # 62 = a fight's barrier. The way to Central Station is closed by the one long wall of the station's front, not by a wall of its own
    _tt(8, "Station Plaza", "kh2_first", (1, 2, 5), range(3), (1, 2)),
    # ---- tt09 ----
    # Free play: both trains stand there, 5 = the one to Sunset Terrace, 6 = the one to the Tower. Each has its own
    # walls, camera walls and light; they close their own exits (11, 25). 1 to 4 = doors and gates that are shut; 7 to 9 = trains that go by outside. Off: 11 = a scene's floor
    _tt(9, "Central Station", "kh2_first", range(1, 10), range(5), (7, 8, 9)),
    # ---- tt10 ----
    # Free play. 1 = the tram on the viaduct (and a mark), 11 to 18 =
    # the houses and the land round about, 3 = a wall for attacks, 2 = faces that stop neither Sora nor attacks. Off: 20 and 21, the barriers of the two
    # jobs with a clock (programs 120, 121). Haze: none (least = most = 255). Looked at 2026-12-24
    _tt(10, "Sunset Terrace", "kh2_fifth", (1, 2, 3, *range(11, 19)), range(3), (1,), shared=(11, 12), seen=(12,)),
    # ---- tt11 ----
    # Free play: 1 = the train that stands at the platform, with its attack and camera walls; only program 6 and one scene are
    # without. 12 to 21 = the land round about. The two exits by train lie in the platform's own long wall, so no wall of theirs is marked as closing them: nobody
    # gets past. The thing that moves far off belongs to group 0. Haze: none. Looked at 2026-12-24
    _tt(11, "Sunset Station", "kh2_fifth", (1, *range(12, 22)), range(3), ()),
    # ---- tt12 ----
    # Free play: 1 = the train on the viaduct (and a mark), 10 to 12 = the town and the land round about. Off: 20, the barrier of
    # the job with a clock. No light faces: all figures have the first colour. Haze: none. Looked at 2026-12-24
    _tt(12, "Sunset Hill", "kh2_fifth", (1, 10, 11, 12), (0,), (1,)),
    # ---- tt25 ----
    # The Mysterious Tower, nine rooms with one way up: 25 26 31 29 38 30 39 27 28 (test_town_tower.py). Its door 9 is the train at Central Station
    # Free play: 1 = the door is shut, 3 = the train that has come, with its walls. Off: 2 = what stands behind the open door, 62 = a fight's barrier
    _tt(25, "Tower", "kh2_fifth", (1, 3), range(2), ()),
    # ---- tt26 ----
    # Free play: only group 0, all programs show it. No sky
    _tt(26, "Tower Entryway", "kh2_fifth", (), range(2), ()),
    # ---- tt31 ----
    # The stairs: one shaft in three files (31, 38, 39), each with the ground of all three flights; 1, 2, 3 = the flight that is there. The others are only seen
    _tt(31, "Tower Wayward Stairs, first flight", "kh2_fifth", (1,), range(2), ()),
    # ---- tt29 ----
    # Free play. 2 = other pieces of floor and furniture for its fight, 61 to 63 = the fight's barriers. 30 is the same
    _tt(29, "Tower Star Chamber", "kh2_fifth", (1,), range(2), ()),
    # ---- tt38 ----
    _tt(38, "Tower Wayward Stairs, second flight", "kh2_fifth", (2,), range(2), ()),
    # ---- tt30 ----
    _tt(30, "Tower Moon Chamber", "kh2_fifth", (1,), range(2), ()),
    # ---- tt39 ----
    _tt(39, "Tower Wayward Stairs, third flight", "kh2_fifth", (3,), range(2), ()),
    # ---- tt27 ----
    # Free play: 1 = Yen Sid's chair with its shadow and walls, 3 = what lies on his table; off only in scenes
    _tt(27, "Tower Sorcerer's Loft", "kh2_fifth", (1, 3), range(2), (1,)),
    # ---- tt28 ----
    # Free play: 1 = the window is shut (2 = open, one scene), 3 = the door's leaf
    _tt(28, "Tower Wardrobe", "kh2_fifth", (1, 3), (0,), ()),
    # ---- tt36 ----
    # Free play: only group 0. 1 = the shutter before the way to the Concourse, shut in the programs 1 to 3 and 28; those that leave it open
    # also load another small map (DATA .ard, code 0E). 2 = a mark no program shows, 20 = the barrier of the job with a clock. No sky, closed on all
    # sides. Looked at 2026-12-24
    _tt(36, "Tunnelway", "kh2_fifth", (), range(2), ()),
    # ---- tt37 ----
    # The area has only group 0, all programs show it. One face of the ground ends just before its wall: nobody falls. No sky, closed on all sides, nothing moves.
    # Looked at 2026-12-24
    _tt(37, "Underground Concourse", "kh2_fifth", (), range(4), ()),
    # ---- tt19 ----
    # Free play: 1 = the light that leads to Betwixt and Between (tt40, no area of ours): only an effect and a mark under the floor. Off: 62 = a fight's barrier. The exit to 40 has
    # no wall: the light stands free in the corner
    _tt(19, "Mansion Basement Hall", "kh2_fifth", (1,), range(3), ()),
    # ---- tt21 ----
    # Free play, after the story: 3 = the great computer broken, with its sparks, 7 = the smaller screens on, 4 = the light over the machine. Off: 1 = a way that is closed, 2 = the
    # computer whole, with its screens (5, 6), 8 = all of it once more with the screens dark: no program shows that. The things that move are the small screens' lines and dials
    _tt(21, "Mansion Computer Room", "kh2_first", (3, 4, 7), range(2), (7,)),
    # ---- tt22 ----
    # The area has only group 0, all programs show it. The thing that "moves" has no motion: it is the missing leaf of one of the pods
    _tt(22, "Mansion Basement Corridor", "kh2_fifth", (), range(2), ()),
    # ---- tt23 ----
    # Free play: the great pod shut (3 and 5, its two halves), 2 = the light in the open doorway. Off: 1 = the doorway closed (fights, scenes), 4 = the pod open. No effects of its own
    _tt(23, "Mansion Pod Room", "kh2_first", (2, 3, 5), (0,), ()),
    # ---- tt01 ----
    # Seen only in the story's scenes: no way in or out, one entry in its middle. The town's door to it is ours (core/town.lua Town.DOORS, D-TOWN-26). Every program shows the same: 1 and 2 = two
    # marks deep under the floor. Off: 3, 4
    _tt(1, "Roxas's Room", "kh2_first", (1, 2), (0,), ()),
    # ---- end ----
)}

DEV = "GMODSORA_TOWN_LATER"
CHECK = "GMODSORA_TOWN_CHECK"      # 1: the bake also looks for what two areas beside a passage draw twice (seam.py twice): half a minute, and it only says it


def wanted(env):
    return {k: a for k, a in ALL.items() if not a.later or env.get(DEV) == "1"}


AREAS = wanted(os.environ)
