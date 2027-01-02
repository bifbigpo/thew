# Wiretap (working title)

A hi-bit pixel art, turn-based game about a police unit building cases against a criminal
network through surveillance, informants and wiretaps. Built in Godot 4.8 with
GDScript, PC first.

Design doc: https://claude.ai/artifact/2FL6E3UUXDSRMruaseGJCE
Implementation plan: https://claude.ai/artifact/1f1rhasdMWafugVVKnwjHD

## How the code is organised

The game is a small **core** that knows nothing about wiretaps, gangs or court,
plus **feature modules** that plug into it.

| Folder | What lives there |
| --- | --- |
| `core/` | Game state, the weekly turn runner, the event bus, pipelines, seeded random numbers, the module loader, save and load, save slots, player settings |
| `modules/<id>/` | One feature each, with a `module.tres` manifest |
| `config/modules.cfg` | Which modules are switched on |
| `office/` | The main menu, the office hub (the room and its section close-ups on top, the control strip along the bottom) and the Esc options menu |
| `portraits/` | The portrait generator (48x48 faces from a seed) |
| `assets/` | Art: office background, pixel font, strip icons |
| `content/` | Gangs, officers, intercept templates, code words (data, not code) |
| `tests/` | Headless tests |

### A week

A turn is one week, run as fixed phases: `plan`, `resolve_jobs`, `city_acts`,
`intercept`, `consequences`, `week_report`. `plan` runs when a week starts; the
rest run, in order, when the player ends the week.

### How modules plug in

A module only touches the game through the `GameContext`:

- **Its own state section** (`state(ctx)`), which is saved automatically.
  It may read other modules' sections but only writes its own.
- **Phase handlers** (`ctx.turns.add_handler(phase, id, callable)`).
- **Events** (`ctx.bus.publish` / `ctx.bus.subscribe`). Publishing an event
  nobody hears is harmless.
- **Pipeline filters** (`ctx.pipelines.add_filter`), so a later feature can
  change what an existing system produces without editing it.
- **Its own random stream** (`rng(ctx)`), so adding a module does not change
  anyone else's numbers.

Modules never call each other directly.

### Adding a module

1. Make `modules/<id>/` with a script that `extends GameModule` and overrides
   `register(ctx)` and, if it has saved data, `new_game(ctx)`.
2. Add `module.tres` (a `ModuleDef`): id, display name, `depends_on`, the
   script, and any screens. `modules/debug_log/` is the smallest example.
3. Add the id to `enabled` in `config/modules.cfg`.

To switch a module off, remove it from `config/modules.cfg`. Its saved data is
kept, so switching it back on restores it. A module whose dependency is off is
skipped with a warning.

## Modules so far

| Module | What it does |
| --- | --- |
| `city_sim` | The gangs in the city (the target and its rivals, listed in `content/city/setup.json`), each generated from the structure and name pools in `content/gangs/` (leader, right hand, enforcers, captains, lieutenants, stash runners, and five-person corner crews), with phones. Jailed corner bosses and lieutenants are replaced from below, and the calls the gangs make each week come from `content/city/call_topics.json`: 5-10 calls or texts a week on each member's phone, 1-5 of them evidence, depending on the gang's `comms_style` (the leader hardly uses one). Things a gang really does (`gang_action` events) become calls worded from `content/city/lingo.json` in the gang's `comms_style` (smart, lazy or dumb), or no call |
| `gang_war` | Wars between gangs (`wars` in `content/city/setup.json`): leaders authorise hits by enforcers on the rival corner nearest their own, emptied corners change hands and are restaffed, aggressive leaders hire muscle, and a side that loses 40% of its corners gives up. Off means no war |
| `staff` | The three officers (`content/staff/officers.json`): Focus, Investigation and Street skills, personality, flaw, experience. A weekly schedule (`content/staff/schedule.json`, `StaffSchedule`): a day shift (08-18) or night shift (20-06, +10% pay) on weekdays, jobs placed on a midnight-to-midnight diary, hours off shift paid as overtime at 1.5x, and jobs done short of sleep (under 8 hours off in the 24 before) at 70% effect, 85% with an office coffee machine. Traits in `content/staff/traits.json` (driven: one free overtime hour a day). Hiring (`content/staff/hiring.json`): candidates offered by command, limited team slots, `StaffCommands.hire` / `dismiss`, and every officer's weekly wage paid from the budget |
| `knowledge` | What the player knows about each person (street name, photo, name, home, car, property, phone, aliases) and the evidence on each person and place, kept apart from the sim's truth. Facts pass through the `intel_fact` pipeline |
| `jobs` | Gives each job its hours and resolves the week's jobs in time order: hand-to-hands, photos, stop and ID, following suspects, arrests (then charge, with charges the DA picks from the evidence in `content/jobs/charges.json`, or release), asking narcotics (about the gang or a known person), record pulls and phone subpoenas (`content/jobs/jobs.json`), reporting what the unit learns |
| `budget` | The unit's money (`content/budget/budget.json`): weekly funds, and spending recorded from `money_spent` events. Off means nothing costs money |
| `evidence` | Physical evidence with hidden tags (`content/evidence/evidence.json`): enforcers' guns carry their prints and crimes, murders can leave casings or the gun at the scene, and shooters dump guns by smarts (ocean, drain, or keep). Adds the jobs visit the scene, search for the weapon, lab prints, print match and ballistics. Off means no evidence and those jobs are refused |
| `scene_reports` | The report an officer writes when they visit a murder scene (`content/scenes/scenes.json`): the street, the victim, how it was done, witnesses and what was recovered. The clues are true: the shooter's looks match their photo, the voice matches the wire, the car is one the gang owns. Opened from CRIMES in the case files, the murder's card on the board or the sergeant's notes. Off means no reports |
| `wiretap` | Phone taps (`content/wiretap/`). Getting one is an officer job: "Write a wiretap affidavit" on a suspect with a known number takes the week; exhaustion is checked (always passes for now), the DA backs it at 5 probable cause points (50% at 4) and a random judge (`judges.json`) sets the length: 4 weeks + points over 5 + the judge. Live from the next week. Each live tap needs "Monitor the wire" each week or its calls go unheard, and costs a weekly fee. Every monitored call or text exchange becomes an intercept with lines, coded phrases to decode from a list and voices to attribute. A business call that is fully decoded counts as evidence (1 probable cause point, 5 at most from calls) against each voice the player named. The DA throws out wrong readings when the unit uses the evidence (affidavit, subpoena or arrest). Wrong decodes are never flagged. Off means no wire |
| `roles` | Finding out what someone above the street does (`content/roles/roles.json`): business calls let true hints about roles slip (the `call_script` pipeline), names heard on calls become name cards until the player matches them to a suspect, and the player tags lines as role clues. With clues from 2 calls pointing the same way, the "Confirm role" job settles it: right puts the role on file, wrong throws those clues out. Other sources of clues publish `role_clue_found`. Off means no hints, tags or name cards |
| `informants` | Turning people into sources (`content/informants/informants.json`): a loyalty score for every gang member, worn down by family, money, temper, charges and evidence; the flip job on anyone held (facing murder they give up who ordered it and still go to prison, otherwise they become an informant); addict informants found on a corner and paid; meetings about one topic or everything; and gangs that find out about members who turned and kill them (dumb, lazy) or make them disappear (smart); addicts are left alone. Off means nobody talks |
| `families` | Gang members' families (`content/families/families.json`): everyone has some of a mother, father, partner, siblings and kids (corner kids only parents and siblings), and some members are brothers or cousins. Calls with family are story or give away something true (a role, a place, a killing). The unit finds relatives on the wire, at a suspect's address, or as a murder victim's next of kin, and the "Talk to family" job gets one true detail at a time. Off means no families |
| `witnesses` | People who saw a murder (`content/witnesses/witnesses.json`), named from the scene report. "Win over a witness" gets a statement against the shooter (+2 probable cause). While the shooter is free the gang may threaten an unprotected witness, who then takes it back, or have them killed; protection costs $100 a week. Off means nobody to go back to |
| `command` | The chain of command (`content/command/command.json`): satisfaction 0-100 moved by events (charges up, murders down), weekly officer offers that come more often and better the happier command is, goals that raise or cut satisfaction, and weekly funds scaled by satisfaction (-50% to +50%). The staff module turns offers into candidates. Command also sometimes asks for a showy stash raid that may hurt the case. Off means no offers |
| `raids` | Stash house raids (`content/raids/raids.json`): probable cause on a place from photos of stash traffic, then pole cameras and trash pulls, a search warrant, and the raid, which seizes the stash, arrests the runner and makes the gang talk more carefully for a few weeks. Off means no raids |
| `weekly_report` | The sergeant's notes on each week: what each officer's actions came to, the player's own moves (charges, releases, taps, hires), murders reported, the wire, command and money. Pops up after End Week (`office/report_popup.gd`) and is kept, every week, in the case files' REPORTS tab. Listens only, so any other module can be off. Off means no notes |
| `debug_log` | Example module that prints each phase. Off by default |

## Running

Open the folder in Godot 4.8 and press Play.

Tests, from the repo root:

```
godot --headless --import            # first time only
godot --headless --script res://tests/run_tests.gd
```

To see the gang and a few weeks of its calls (weeks, then seed):

```
godot --headless --script res://tools/sim_report.gd -- 2 1
```

To play a few weeks with fixed assignments and print the board (weeks, then seed):

```
godot --headless --script res://tools/case_report.gd -- 5 1
```

## Screen and art

The game renders at 640x360, scaled 3x to 1920x1080 with integer scaling.
The bottom 72 pixels are the control strip: week, money and heat, then one
button per section (Office, Board, Wire, Staff, Files, Boss; keys 1 to 6)
and End week. The rest shows the chosen section. Office is the room itself,
side-on; click the cork board, the wire desk, the squad's desk, the files or
the lieutenant's door to open that section. `OfficeHub.BACKGROUNDS` maps
office level to background art, for upgrades later.

The cork board (`office/sections/board_screen.gd`) is an org chart laid out
like a tournament bracket, from the leader down to the slingers on each
corner (`modules/board/board_chart.gd`, sizes in `content/board/org_chart.json`).
Known suspects start loose on the left: drag one into a slot to place them
(corner cards go in the corner row between the bosses and the slingers),
out of the chart to take them off. Evidence, places and crimes start loose on
the right: drag from a person's pin to one of them to tie it with string,
right-click a string to cut it. Yellow NAME HEARD cards under the suspects are
names from the wire with no face yet: drop one on a suspect to match them. Drag empty cork or use the wheel to look
around. The `board` module keeps slots, card positions and strings
(`BoardCommands`); placements are the player's guess and never checked.
PLACE KNOWN ROLES (`BoardRoles`) fills the chart with everyone whose role is on file.

The board's CITY MAP tab (`office/sections/city_map_view.gd`) puts what the unit
knows where it is: corners in the colour of the gang last seen holding them,
with the crew seen there, stash houses, suspects' homes and murders. Click a
marker for its card, which has a button for every job that can be done there.
The city is the same in every game and lives in `content/city/map.json`: a line
of points per street, the river, the coast and the blocks of flats. `CityMap`
(`modules/city_sim/city_map.gd`) works out where a place is from its name alone
("Dock Street and Pier Road", "14 Ferry Road", "Flat 3, Dock House"), so spots
are never saved. Every street in a gang's name pool must be on the map. The
pictures, one per zoom level, are drawn from the same file: after changing it run
`python3 tools/art/city_map.py`. `tools/map_screenshots.gd` takes shots of it.

The squad screen (`office/sections/staff_screen.gd`) plans the week: pick an
officer to see their week as a diary (Monday to Sunday, midnight to
midnight, their shift shaded). + ADD JOB chooses a job (hours and odds shown,
greyed with the reason when it can't be done) and its target, then click the
diary to put it in. Drag a job to move it, right-click to take it off. Amber
marks overtime hours, a red frame a job done tired. The shift button swaps
day and night.
+ HIRE lists the officers command offers (traits, wage, when the offer ends)
with free slots and the wage bill; DISMISS lets an officer go.

The lieutenant's office (`office/sections/boss_screen.gd`) shows command: the
lieutenant's face follows its mood, with a satisfaction bar, the current goal
and any request from upstairs, and a ledger of what moved its mood.

The case files (`office/sections/files_screen.gd`) are a manila folder with
five tabs: suspects (each known person's file: photo, PC, custody and tap
stamps, every detail class with the week and source it came from, and a
history), locations (every known place, its probable cause and who was seen
there), evidence (everything collected; click a row for its picture and what
it shows), crimes (incidents the unit knows of, with scene reports) and
reports (the sergeant's notes on each week). Everything comes from the knowledge state, so
the files only show what the unit has learned.

The wire room (`office/sections/wire_screen.gd`) is a computer screen:
intercepted calls on the left, the chosen transcript on the right. Click a
highlighted coded word to pick its meaning (shown as a note over the word),
and click WHO? beside a voice to pick the suspect. It reads the `wiretap`
section and acts through `WiretapCommands`.

Evidence pictures are 62x32 PNGs in `assets/evidence/`, drawn by
`tools/art/evidence.py`. `EvidencePictures` (`office/evidence_pictures.gd`)
says which one a piece of evidence gets, for the cork board and the case
files. A gun keeps the same picture for good, and one fished out of a drain is
rusty. All casings look alike, so a picture never gives away what ballistics
would. A new evidence kind needs a line in `EvidencePictures.BY_KIND`;
without one its card just shows text.

Portraits come from `PortraitGenerator.generate(seed, role, traits)`: 48x48
pixel art mixed from hand-placed parts, with mood (tired, angry, smug) and
flaws (alcoholic). The parts are letter pictures in
`content/portraits/parts.json`, their colours are in `colours.json`, and
`names.json` says which first names are women's so faces match names.
Officers' looks are in `content/portraits/officers.json`. To see a sheet of faces:

```
godot --headless --script res://tools/portrait_sheet.gd -- /tmp/faces.png 1
```

The office background is drawn by `tools/art/office_scene.py` (Python with
Pillow) and saved as `assets/office/office_bg.png`.

Everything on screen uses one shared 128-colour palette,
`assets/palette/wiretap128.png` (`GamePalette` in Godot). Generated
portraits snap to it automatically. After redrawing any art in Python, snap
it with `python3 tools/art/apply_palette.py <image.png>...`. To rebuild the
palette itself from sample art: `python3 tools/art/build_palette.py <images>`.

The game shows the art through a graded copy of the palette, picked in the
options menu (`GamePalette.VARIANTS`: standard, grime and neon).
Each base colour is swapped for the entry at the same index, so art stays
drawn in the base palette and a new look is one swatch. Make one with
`python3 tools/art/grade_palette.py <name>` and add it to `VARIANTS`.

To screenshot the office
screens (needs a display, for example xvfb-run):

```
xvfb-run -a godot --rendering-driver opengl3 --script res://tools/office_screenshots.gd
```

To watch the gang war week by week (weeks, then seed):

```
godot --headless --script res://tools/war_report.gd -- 30 1
```

## Exporting a Windows build

Needs the Godot 4.8 export templates (Editor > Manage Export Templates).
From the editor: Project > Export > Windows Desktop. From the command line:

```
godot --headless --export-release "Windows Desktop" build/windows/Wiretap.exe
```
