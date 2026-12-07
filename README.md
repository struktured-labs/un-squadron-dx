# U.N. Squadron DX

Rumble support for *U.N. Squadron* (SNES, Capcom 1991), built on Vitor Vilela's
public **FastROM v1.0** patch, plus an optional "Gamer forced" difficulty lock and
the **DX extras** layer:

- a **performance pass** that removes the remaining FastROM lag in busy scenes
  without changing gameplay (verified frame by frame against FastROM+rumble);
- a **convoy-mission skip**: hold Start to end the timed supply-truck mission
  with the full reward;
- an optional **L/R special-weapon cycling** setting on the OPTION MODE screen
  (default OFF).

This repository ships **patches only**. It does not include the original game or
the FastROM patch.

## Credits

- **Vitor Vilela** — FastROM patch that removes most of the original game's
  slowdown: [VitorVilela7/fastrom](https://github.com/VitorVilela7/fastrom)
  (U.N. Squadron patch v1.0, project release v1.40). Apply his patch first.
- **struktured labs** — rumble, the Gamer-forced option, the DX extras
  (performance pass, convoy skip, L/R cycling), build tools, and tests.
- Original game © Capcom.

## Which patch to use

You need an unheadered **U.N. Squadron (USA)** ROM (1,048,576 bytes).

1. Apply Vitor's FastROM BPS (`un-squadron.bps` from
   [fastrom v1.40](https://github.com/VitorVilela7/fastrom/releases/tag/v1.40)).
2. Apply one of the patches below, on top of that FastROM ROM.

| Patch | Apply to | Result |
|---|---|---|
| `patches/un-squadron-rumble_for-fastrom.ips` / `.bps` | FastROM ROM | FastROM + rumble |
| `patches/un-squadron-gamer-rumble_for-fastrom.ips` / `.bps` | FastROM ROM | FastROM + Gamer forced + rumble |
| `patches/un-squadron-gamer_for-fastrom.ips` / `.bps` | FastROM ROM | FastROM + Gamer forced, no rumble |
| `patches/un-squadron-rumble-slowrom_for-stock.ips` / `.bps` | stock USA ROM | rumble only (original SlowROM speed) |
| `patches/un-squadron-rumble-opt_for-fastrom.ips` / `.bps` | FastROM ROM | FastROM + rumble + DX extras |
| `patches/un-squadron-gamer-rumble-opt_for-fastrom.ips` / `.bps` | FastROM ROM | FastROM + Gamer forced + rumble + DX extras |
| `patches/un-squadron-opt_for-fastrom.ips` / `.bps` | FastROM ROM | FastROM + DX extras, no rumble |
| `patches/un-squadron-lrsel_for-fastrom.ips` / `.bps` | FastROM ROM | FastROM + L/R cycling option only |

"DX extras" = performance pass + convoy skip + L/R cycling option (`asm/opt.asm`,
`asm/cargoskip.asm`, `asm/lrsel.asm`). The extras are FastROM-only (no SlowROM
port).

IPS and BPS are equivalent; use whichever your patcher supports (Flips, beat, etc.).

**FastROM + rumble in one step from the stock ROM** is not shipped here. Vitor's
FastROM repository does not include a license, so this project does not
redistribute his patch or a derived combined patch. Apply his patch yourself,
then ours.

## Expected checksums (CRC32)

| ROM | CRC32 | SHA256 |
|---|---|---|
| Stock USA (input) | `231F0F67` | `0b155a54b6134601fc0791252a63ca73efd522667c3d6fd7a44f5b3c500039d7` |
| After Vitor's FastROM v1.0 | `25BDAF1F` | `10cfc2c04d6b31453db20725749b74a6a7d0a40da506ab15cf42ee5f21299827` |
| FastROM + rumble | `7CED6519` | `d44887700243b9e4f18976a72fd88aa5dda2a23dbba301f83d3a2bc5a795bf42` |
| FastROM + Gamer forced + rumble | `16183090` | `df9c32e60d9a9fc5b621de4210ea1c9b9d0dc2c817a106feb03f2d054335c5e8` |
| Stock + rumble only (SlowROM) | `8A8540B2` | `54588adf6ddcba2d160ca705348cca999087d8e2fa3307a640ae3948667de335` |
| FastROM + rumble + DX extras | `5F67CC9F` | `42450cdcb17b790263bf18c0d7910aa47e56a296f0649fe2a667fb355c79eee9` |
| FastROM + Gamer forced + rumble + DX extras | `35929916` | `337fc9e77a41bcf3a2e019214ad9555f685be4c75fa71133b1c4f9c387d7107a` |
| FastROM + DX extras (no rumble) | `CBA3562F` | `379b71a2bc2929196ad4d460806c31f3a2f42c48b1ec95e5904b6680ba17b80f` |
| FastROM + L/R cycling option only | `B13AD1C0` | `33f4463b9fa2d7d99b5248a976bb2121a7723a8364ed8074b43d65c423e64192` |

## Rumble

Protocol: Limited Run Games "SNES Rumble" (sentry `$72`, then a level byte;
high nibble = strong motor, low nibble = weak). Port 1 only. Same approach as
Trinea DX and the River City Ransom SNES port.

**Hardware:** a rumble-capable pad on a SNES / SNES Jr, or the MiSTer SNES core
with rumble support (SNES_20260325 or later, including SNES_20260603). A
standard pad has no pin-6 line, so the extra writes are ignored.

**Triggers** (higher rank replaces a lower one; the same event does not restart
a running pulse):

| Rank | Event | Hook |
|---|---|---|
| 1 | Special weapon fired (bombs, missiles, …) | `$04:E7BC` (ammo spent) |
| 2 | Mega Crush fired (weapon type `$0A`) | `$04:E7BC` |
| 3 | Big explosion (boss / large-enemy death sound `$43`) | `$03:FDE2` |
| 4 | Player hit (energy lost, DANGER) | `$04:E1D5` |
| 5 | Player shot down | `$04:E1EE` |

The frame step runs at `$00:836D` (end of NMI). Code lives in a unused tail of
bank `$09` (`$89:FD40`). Pause cancels rumble. Attract/demo playback is gated
on `$00A7` (non-zero in the intro/title/demo loop, 0 in a real game): no new
pulses, and any active pulse is cancelled with off packets, including the frame
after `$00A7` clears so Start cannot leave a motor running. Continuous rumble is
capped, and levels are floored/capped so a RumbleShock motor on a SNES Jr actually
starts.

## Gamer-forced variant

U.N. Squadron has a hidden fourth difficulty, **GAMER** (value 3 in `$7EFFD6` /
`$B0`). The Gamer-forced patches lock it on:

- `$00:B15E` and `$00:C431`: `LDA $7EFFD6` → `LDA #$03`
- `$00:C23F` and `$00:C258`: options inc/dec `AND #$03` → `LDA #$03`

This is a 10-byte change on top of FastROM (plus the header checksum). It
matches the `U.N. Squadron (USA) (FastROM, Gamer forced).sfc` build (CRC32
`825C4169`) used in earlier play.

## Performance pass (`asm/opt.asm`)

FastROM already removes most slowdown, but busy scenes still drop frames
(CPU load p95 0.85-0.9 of a frame, peaks above 1.0). The pass rewrites the
hottest routines in free ROM. Each hook is documented in the source:

| Hook | Original | Replacement |
|---|---|---|
| `$00:E8B5` | OAM / metasprite builder (`E8B5` + `E956`): per piece, 16-bit position maths and OAM high-table bit packing through a slot loop | `JSL` to `$8A:FD88`: unrolled slot scan, the same pieces in the same order (forward / reverse on alternate frames, as the original), high-table bits packed on the fly, 8-at-a-time clear of unused entries. Exits with C=1 as the RNG caller at `$00:DAB5` needs. |
| `$00:E301`, `$00:E36C` | bullet-vs-enemy inner loops: every live enemy walks all 14 player-shot slots (~30 cycles even for an empty slot) | `JSR` to an unrolled walk at `$80:FD60` (7 cycles per empty slot); the original pair bodies are called unchanged, with the loop exits turned into `RTS` |
| `$00:E12D` | object dispatcher, 65 slots, ~37 cycles per empty slot | `JML $8B:FE7E`: skips 4 empty slots at a time (~13 cycles per slot); live slots go through the original per-slot code, so every handler sees the same registers, flags and `$2E` |
| `$03:F943` | scroll-follow adjust of all objects (~31 cycles per slot) | `JML $88:FE4D`: the same arithmetic, 4 slots tested with one `OR` |

**Gameplay is unchanged.** `tools/equiv.sh` replays the same input, keyed to
game frames (not video frames), on FastROM+rumble and on the optimised ROM from
power-on with zeroed RAM. It compares the low 8 KB of WRAM ($0000-$1FFF: every
object, the RNG `$CD-$D0`, score, timers) **every game frame**, and full
128 KB WRAM snapshots every 300 game frames. The run covers 5 stages
(nodes 0, 2, 6, 9, 10) x 5,000 game frames with a weaving bot, and 3 stages
x 5,500 with a heavy bot. The only differences:

- `$006B`, the NMI counter, which only counts frames (its only reader is its own `INC` in the NMI). The optimised build takes one fewer lag NMI while a stage loads.
- `$7EF80C`, rumble's frame tick, which counts NMIs for the same reason.
- `$7EF810-$7EF815`, the cargo-skip and L/R work bytes (in the shipped build).

The equivalence checker ignores DP scratch `$20-$2F` (verified dead outside
the routines that write it: `test/liveness.lua`) and unused stack bytes.

Tried and dropped: rewriting the stage-03 raster table builder `$03:E55C`.
It is a fixed ~3,100 cycles per frame on one stage only, and that stage
already has 40% headroom with the pass applied.

### Profiling summary

Lag frames in play (heavy bot: fire, special weapon every 24 frames with
test-only ammo refill, weaving; God mode test cheat; 7,000 game frames per
stage, or until the stage ends). Measured headless on Mesen2 with
`tools/survey.sh` and `tools/lag_table.py`:

| Stage (map node) | Stock | FastROM | FastROM + rumble | FastROM + rumble + DX extras |
|---|---|---|---|---|
| 00, stage 1 incl. boss (0) | 2.47% (load p95 0.92) | 0.42% (0.77) | 0.50% (0.78) | **0.00%** (0.58) |
| 03 (2) | 5.43% (1.01) | 0.03% (0.85) | 0.12% (0.86) | **0.00%** (0.61) |
| 06 (6) | 5.78% (1.02) | 0.46% (0.85) | 0.58% (0.87) | **0.00%** (0.65) |
| 0A (9) | 6.58% (1.05) | 0.63% (0.88) | 0.95% (0.89) | **0.00%** (0.64) |

"Load" is CPU time per game frame as a fraction of one video frame (p95);
above 1.0 a frame is dropped. Stage 1's remaining 0.30% of all frames are
the stage-clear transition (a load, not gameplay), and they are the same on
every build.

**Boss fights and the busiest scenes** (`test/bossfight.lua`, `tools/bossfight.sh`,
`tools/bossfight_table.py`). An aggressive bot plays every stage from the start
through the boss kill. It fires the vulcan at the maximum rate, a special every
24 frames and Mega Crush every 6 s (test-only ammo refill and God mode), and it
steers next to the enemy with the most HP. The table shows each stage's worst
600-game-frame window by stock lag, measured on the same game frames in every
build. The State hashes every 60 game frames (2,714 checkpoints) were identical
in all builds, so every build played exactly the same fight. Cell: lag % / max
CPU load / longest slowdown run (consecutive game frames that each dropped a
frame).

| Stage (worst window) | Stock | FastROM | FastROM + rumble | **DX** | Stock, GAMER | Gamer + rumble | **Gamer DX** |
|---|---|---|---|---|---|---|---|
| 03 armored train | 23.7% / 1.32 / 71 | 4.9% / 1.11 / 17 | 5.5% / 1.12 / 17 | **0% / 0.76 / 0** | 22.5% / 1.19 / 34 | 0.2% / 1.01 / 1 | **0% / 0.69 / 0** |
| 07 gunship | 23.6% / 1.29 / 53 | 2.3% / 1.08 / 4 | 3.4% / 1.09 / 5 | **0% / 0.65 / 0** | 25.6% / 1.27 / 67 | 3.7% / 1.07 / 5 | **0% / 0.66 / 0** |
| 02 dome fortress | 21.5% / 1.40 / 54 | 7.4% / 1.18 / 22 | 8.4% / 1.22 / 23 | **0% / 0.82 / 0** | 23.2% / 1.35 / 68 | 6.0% / 1.14 / 15 | **0% / 0.78 / 0** |
| 06 battleship | 16.2% / 1.21 / 31 | 0.7% / 1.02 / 1 | 0.8% / 1.05 / 2 | **0% / 0.75 / 0** | 13.9% / 1.15 / 13 | 0% / 0.97 / 0 | **0% / 0.69 / 0** |
| 0A submarine | 13.7% / 1.25 / 60 | 1.3% / 1.05 / 4 | 2.1% / 1.08 / 6 | **0% / 0.78 / 0** | 17.1% / 1.52 / 52 | 11.1% / 1.29 / 34 | **0% / 0.86 / 0** |
| 04 stealth bomber | 9.8% / 1.40 / 39 | 5.4% / 1.18 / 21 | 5.5% / 1.19 / 22 | **0% / 0.83 / 0** | 15.1% / 1.24 / 61 | 1.5% / 1.05 / 3 | **0% / 0.76 / 0** |
| 05 laser cave | 7.3% / 1.27 / 42 | 0.8% / 1.06 / 3 | 1.3% / 1.07 / 3 | **0% / 0.71 / 0** | 19.7% / 1.28 / 45 | 4.0% / 1.08 / 7 | **0% / 0.73 / 0** |
| 08 sky fighters | 5.2% / 1.18 / 9 | 0% / 0.99 / 0 | 0% / 0.99 / 0 | **0% / 0.68 / 0** | 7.3% / 1.27 / 25 | 1.2% / 1.07 / 2 | **0% / 0.74 / 0** |
| 01 flying wing | 2.9% / 1.09 / 12 | 0% / 0.92 / 0 | 0% / 0.94 / 0 | **0% / 0.66 / 0** | 6.3% / 1.16 / 34 | 0% / 0.99 / 0 | **0% / 0.66 / 0** |
| 00 stage 1, tank | 1.6% / 1.06 / 2 | 0% / 0.89 / 0 | 0% / 0.90 / 0 | **0% / 0.63 / 0** | 4.8% / 1.10 / 6 | 0% / 0.94 / 0 | **0% / 0.67 / 0** |
| 09 convoy | 0.2% / 1.02 / 1 | 0% / 0.85 / 0 | 0% / 0.86 / 0 | **0% / 0.59 / 0** | 0.3% / 1.02 / 1 | 0% / 0.86 / 0 | **0% / 0.58 / 0** |

Over all 11 stages together, the DX build has 0 lag frames in either
difficulty. Its highest single-frame CPU load is 0.83 of a frame at normal
difficulty and 0.87 on GAMER (FastROM + rumble: 1.23 and 1.29; stock: 1.44
and 1.52). The longest run of consecutive lag frames is always 1 on every
build, because the game never misses two NMIs in a row. Slowdown shows up as
runs of half-speed game frames, which the last number counts. Measured on
Mesen2's cycle-accurate core, not on hardware.

CPU time by routine (share of all CPU cycles, idle included; stage 03,
3,000 game frames, `tools/hotspots.sh`):

| Routine | FastROM + rumble | + DX extras |
|---|---|---|
| idle (main loop waiting for NMI) | 34.9% | 52.6% |
| OAM / metasprite builder (`$00:E8B5`, `$00:E956`) | 29.3% | 17.1% |
| bullet-vs-enemy collision (`$00:E24E`) | 7.5% | 5.2% |
| raster table `$03:E55C` (this stage only, untouched) | 6.4% | 6.6% |
| object dispatcher (`$00:E12D`) | 5.8% | 4.5% |
| scroll-follow adjust (`$03:F943`) | 4.2% | 1.9% |
| NMI | 2.5% | 2.5% |
| hitbox test (`$00:E4FC`, untouched) | 1.2% | 1.2% |

Stages 06 and 0A show the same picture: idle 48.7% -> 64.8% and 46.0% -> 63.2%,
OAM 25% -> 15%.

## Convoy-mission skip (`asm/cargoskip.asm`, issue #1)

The green supply-truck nodes on the map (stage `$09`) are a timed mission:
destroy the three cargo carriers before a 43-second clock runs out.

**How to use:** in that mission, press **Start** (the game pauses as usual) and
**keep holding it** for 2.5 seconds (`!CARGO_HOLD_FRAMES = 150` game frames,
one constant in the source). The game unpauses and the mission ends exactly as
if the last cargo carrier had just been destroyed:

- remaining carriers turn into explosions;
- the clock stops at the time left;
- the results screen awards the full bonus.

A normal tap still pauses and unpauses. Pressing Start while paused unpauses,
as before, so holding it then does nothing.

**Reward:** the game's results task gives a fixed per-stage bonus (tables
`$81:9B63` / `$81:9B79`, stage `$09`: 5,000 points and $20,000) when the mission
was not failed (`$B2 = 0`), otherwise "NO BONUS". It then refunds unused
special-weapon ammo. The time left on the clock is not part of the reward
(nothing reads it after the mission ends), and the carriers themselves give no
points. The skip takes the game's own full-clear path, so the reward matches a
real full clear.

Never active outside stage `$09`, in attract/demo (`$00A7`), once the mission
has ended, or in the shop and menus.

## L/R special-weapon cycling (`asm/lrsel.asm`)

**How the stock game selects special weapons:**

- **Before a mission:** you buy special weapons in the shop. Each owned weapon
  takes a slot (ids `$E8-$F2`, ammo `$DD-$E7`); `$D4` is the selected slot.
- **In flight:** the **CHANGE** button (OPTION MODE -> CONTROL PAD; default
  **X**, assignable to A/B/X/Y/L/R) selects the **next** slot.
  - The selector is `$00:FCBA`, which runs every frame, even while paused.
  - It wraps around and skips empty slots and slots with no ammo.
  - Selecting updates the HUD (`JSL $80:CCF9`) and plays sound `$3A`.
- There is no "previous" button.
- L and R do nothing in flight unless you assign them to VULCAN, S.WEAPON or
  CHANGE.

**The option:** OPTION MODE has a new row, **LR CHANGE**, between SOUND MODE and
EXIT. Move to it with up/down and press left/right to switch **ON/OFF**. It is
**OFF** by default; it is cleared at power-on with the game's own option
defaults and, like the other options, survives a soft reset.

When ON, in flight:

- **R** selects the next owned special weapon and **L** the previous one,
  with wrap-around.
- The skip rules (empty slot, no ammo) and side effects (HUD update, sound
  `$3A`) are the same as the stock CHANGE button.
- Holding the button moves one step. L/R and CHANGE in the same frame move
  one step (L/R wins).
- A shoulder button you assigned to VULCAN, S.WEAPON or CHANGE keeps only that
  role.
- Never during attract/demo (`$00A7`).

When OFF, behaviour is the stock game's.

## Building from source

You need [Asar](https://github.com/RPGHacker/asar) 1.91 on your `PATH` (or set
`ASAR` to the binary), Python 3, and your own stock USA ROM.

```text
# place the stock ROM and Vitor's FastROM BPS (names may vary) in roms/:
#   roms/U.N. Squadron (USA).sfc
#   roms/fastrom-v1.0-vitorvilela.bps   # or un-squadron.bps; or pass --fastrom-bps
python3 tools/build.py
```

`build/` gets the patched ROMs (not committed), including
`un-squadron-fastrom-rumble-opt.sfc` and `un-squadron-fastrom-gamer-rumble-opt.sfc`. `patches/` gets the IPS/BPS
files this repo ships, plus combined stock-to-FastROM+rumble patches under
`build/patches/` for local use only (not published; see licensing note above).

## Tests

Headless Mesen2 under a private Xvfb (no GUI on the host display):

- Stage 1 through the first boss: special, Mega Crush, big explosions, and hits
  all fire the expected rumble packets (MiSTer-style decode). No rumble on the
  title, intro, shop, or pause screens. Off packets follow each pulse. FastROM
  lag-frame rate is unchanged with rumble added (0.1% vs 1.1% on stock).
- A separate no-cheat run confirmed the death pulse, then silence on the
  following menus.
- The Gamer-forced rumble ROM boots to stage 1 with difficulty 3.
- Attract/demo: idling on the title through several demo cycles produces zero
  rumble packets, even though the demo still fires specials and explosions.
  Pressing Start out of a demo leaves no pulse running.

- DX extras (`tools/run_all_tests.sh`, on both shipped DX ROMs): every test
  above again, plus:
  - `test/cargoskip.lua` (`tools/test_cargoskip.sh`):
    - holding Start skips after exactly 150 frames, with the reward identical
      to a real full clear;
    - a tap pauses and unpauses;
    - no skip in other stages or in attract.
  - `test/lrsel.lua`, menu: default OFF; left/right toggle; navigation keeps
    the value; the flag survives into a stage.
  - `test/lrsel.lua`, flight:
    - stock X cycling unchanged; OFF ignores L/R;
    - ON: R next and L previous, with wrap and skipping, one HUD update and
      one sound each; hold = one step; R+X = one step;
    - fire, special, attract gate and pause still work;
    - L/R assigned to CHANGE keeps the stock role.
  - `tools/equiv.sh`: WRAM equivalence against FastROM+rumble (see
    Performance pass).

### Known gaps

- Stages 2+ have not been scripted. Other bosses are expected to use the same
  `$43` explosion sound, but that is unverified.
- Ordinary small-enemy kills (sound `$2c`) do not rumble, to avoid constant
  buzzing in a shooter.
- Rumble has been verified in emulator (bus decode + RAM state) and the ROM has
  been loaded on a rumble-capable MiSTer SNES core, but it has not yet been
  felt on a physical SNES Jr / MiSTer pad.

## License

The code and patches in this repository are MIT. See `LICENSE`. The original
game and Vitor Vilela's FastROM patch are not covered by that license and are
not included.
