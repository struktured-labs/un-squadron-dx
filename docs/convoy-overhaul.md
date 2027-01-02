# U.N. Squadron DX — Convoy Overhaul Design Spec

Branch: `feat/convoy-overhaul` (branched off `feat/perf-and-cargo-skip` at `937d0dd`).
Goal: transform the stock EX supply-convoy side mission (`$AF = $09`) from a static, 100%-memorizable 43-second run with two identical pillars and a flat $20k payout into a replayable, procedurally generated side-mission system with scored ranks, gold bounty jets, varied/threadable pillar obstacles, convoy variants, and Saki debrief integration.

---

## 1. Reverse-Engineered Engine Map (Stock EX Stage, `$AF = $09`)

All addresses are FastROM LoROM (`bank | $80`, SlowROM mirror `bank & $7F`).

| Subsystem | Address / Range | Details |
|---|---|---|
| Stage script table | `$81:8EA2[stage*2]` | Stage 9 pointer = `$84:A202` (24 bytes, 3 entries, terminated by `$0000` at `$84:A21A`). |
| EX stage init | `$82:F150` (script entry at `camX = $0012`) | Spawns controller `$14C0` (`$84:C637`), queues VRAM DMA, spawns 3 cargo trucks (`$1500/$1540/$1580`, `$84:C742`, worldX `$0600/$0660/$05A0`, worldY `$01C0`), spawns 2 turrets (`$16C0/$1700` via `JSL $82:9699` at `$0630/$05D0`), sets `$14F0 = 3`. |
| EX clock controller | `$84:C637` (init) / `$84:C64A` (tick) | Slot `$14C0`. Starts at 43.00s (`$14F3=$43, $14F2=$00, $14F1=$00`), ticks `-$0166` BCD/game-frame. Expiry (`$84:C668`) sets `$AB=$88, $B2=$88`. Frozen on clear and still readable at results screen. |
| Cargo trucks | `$84:C742` (init) / `$84:C764` (tick) / `$84:C773` (hit) | HP `$18`. Kill path (`$84:C795`) decrements `$14F0`; on 0 clears `$14C0`, starts results task `$00:CFAE`, sets `$AB=$88`. |
| EX camera | `$83:F10A` (right) / `$83:F15D` (left) / `$83:F21C` (parabolic Y) | Oscillates `camX` (`$0FD1`) between `$0000` and `$0B40` at ±6 px/frame (`$0600`/`$FA00`). Bottom of canyon is `camX = $0600` (where trucks sit). |
| BG1 tilemap in WRAM | `$7F:0000–$7F:FFFF` | Up to 32 screens × 2 KB (`$0800` B, 32×32 SNES tilemap words). EX uses screens `0..9` (`$7F:0000–$7F:4FFF`); **screens `10..31` (`$7F:5000–$7F:FFFF`, 44 KB) are completely free**. |
| BG1 screen map | `$81:AB8A` (via `$81:A49E[9*2]`, stored in `$C6`) | 64 bytes (2 rows × 32 screens). Row 0 = all `$00` (sky). Row 1 = `02 02 02 02 09 02 02 09 02 ...`. Screen `$02` (`$7F:1000`) = flat canyon floor; **Screen `$09` (`$7F:4800`) = rock pillar** (54 tiles at rows 17–25, cols 10–15). That is why stock EX always has exactly two identical pillars (at screen X=4 and X=7). |
| BG1 column streamer | `$83:F419` (called from `$83:F1E0`) | Reads 32-word vertical column from `$7F:0000 + (screen<<11) + col*2` on every 8 px horizontal scroll and DMAs to VRAM `$5000/$5400`. |
| Terrain collision bitmap | `$7E:A000–$7E:BFFF` (8 KB) | 1 bit per 8×8 tile (64 rows × 1024 cols = 128 B/row). Built at stage load `$80:E6AA–$80:E71B` from `$0B:DA00` templates using EX collision screen map `$81:AC0A` (`row1: 01 01 01 01 17 01 01 17 01 ...`, template `$17` = pillar rows 18–24, cols 11–14, `$7800`). |
| Terrain collision check | `$83:FCFD` (called from player `$84:E4EB`) | Computes `word_off = (ty<<7) | ((tx>>4)<<1)`, tests `$7EA000,x` against bitmask table `$81:F8F4` (`1 << (tx & 15)`). Non-zero = solid -> triggers `$84:E1D5` hit. |
| Stock RNG | `$83:FB39` | 4-byte state `$00CD–$00D0`, index `$00D1`. **Zeroed at every stage start (`$80:C576`)**, so stock gameplay is deterministic. |
| Bounty jet spawner | `$82:CCC6` (from right) / `$82:CCD1` (from left), init `$82:CCF7` | Writes `type=$80`, handler `$02:CCF7`, `$30=side`, `$14=y` into enemy pool `$1740–$1A80`. Stock template `$74` (HP 3, tile base `$01C0`, pal 4) flies across and pays `$300 + 100 pts` on kill via `$83:FE1E/$83:FE30`. |
| Results screen | `$80:D07B–$80:D11F` | Loads `$0F04` (pts, EX=`$0050`) and `$0F06` (money, EX=`$0200`) at `$80:D08C–$80:D09B`. Counts down by **`$0010` BCD/frame** at `$80:D0C3–$80:D11C` (all injected bonuses MUST be multiples of `$0010` BCD = $1,000 / 1,000 pts to avoid underflow!). Draws BG3 text via `$80:860A` (`$0400` DMA queue). BG3 VRAM font on results screen is standard ASCII (`$21–$7A`, `$00`=space). |
| Player hit / special hooks | `$84:E1D5` (hit), `$84:E7BC` (special fire) | Already hooked by `rumble.asm` / `quips.asm` / `debrief.asm`; chain cleanly using `read3()`. |

---

## 2. 2 MB ROM Expansion & Memory Map

### ROM Expansion (1 MB -> 2 MB)
- Stock & FastROM base: 1 MB (`$100000` bytes, 32 banks `$80–$9F`), header `MapMode ($FFD5) = $30` (FastROM LoROM), `RomSize ($FFD7) = $0A`.
- Expanded DX ROM: **2 MB (`$200000` bytes, 64 banks `$80–$BF`)**, `RomSize ($FFD7) = $0B`, checksum fixed across all 2 MB.
- Banks `$80–$9F` remain byte-compatible with all existing patches (`rumble`, `opt`, `cargoskip`, `dxdefaults`, `lrsel`, `mickey`, `quips`, `mccoy`, `debrief`).
- New convoy overhaul code and data reside in **bank `$A0` (`$A0:8000–$A0:FFFF`, 32 KB)**, with banks `$A1–$BF` (992 KB) reserved for Phase 2–3 variants, custom palettes, and future DX content.
- Only tiny JSL hooks are placed in banks `$80`, `$82`, `$84` (chaining cleanly with existing hooks via Asar `read3()`).
- `tools/build.py` expands the base buffer to 2 MB for DX builds (`fo`, `fro`, `gfo`), sets `$7FD7 = $0B`, and emits BPS patches (and updated IPS supporting expansion) against 1 MB FastROM/stock.

### WRAM Allocation (`$7EF940–$7EF9BF`, 128 bytes)
Existing WRAM usage:
- `$7EF800–$7EF80F`: `rumble.asm`
- `$7EF810–$7EF81E`: `cargoskip.asm` + `lrsel.asm`
- `$7EF823–$7EF825`: `quips.asm`
- `$7EF826–$7EF82D`, `$7EF840–$7EF93F`: `debrief.asm`
- `$7EF830–$7EF836`: `mccoy.asm`

New Convoy WRAM block (disjoint from all above, verified untouched by stock game):

| Address | Size | Name | Purpose |
|---|---:|---|---|
| `$7EF940` | 1 | `!CV_SIG` | Signature `$C5` (guards against random power-on WRAM garbage) |
| `$7EF941` | 1 | `!CV_VER` | Struct version `$01` |
| `$7EF942–$7EF943` | 2 | `!CV_SEED` | Active 16-bit seed for current EX run |
| `$7EF944–$7EF945` | 2 | `!CV_RNG` | Live 16-bit xorshift PRNG state |
| `$7EF946` | 1 | `!CV_FORCE` | Test override flag: `$A5` = use `!CV_FSEED` instead of live entropy |
| `$7EF947–$7EF948` | 2 | `!CV_FSEED` | Forced 16-bit seed for deterministic Lua tests |
| `$7EF949` | 1 | `!CV_VAR` | Variant ID (Phase 1: `0`=Canyon Run; Phase 2–3: `1..4`) |
| `$7EF94A` | 1 | `!CV_HITS` | Player hits taken during this EX run (sat `$FF`) |
| `$7EF94B` | 1 | `!CV_SP` | Special weapons fired during this EX run (sat `$FF`) |
| `$7EF94C` | 1 | `!CV_BKILL` | Bounty jets destroyed this EX run |
| `$7EF94D` | 1 | `!CV_BSPWN` | Bounty jets spawned so far this EX run |
| `$7EF94E` | 1 | `!CV_SKIP` | `1` if `cargoskip.asm` hold-SELECT skip was used (forfeits all bonuses) |
| `$7EF94F` | 1 | `!CV_RANK` | Computed rank (`0=S, 1=A, 2=B, 3=C, 4=D, $FF=none/skip/timeout`) |
| `$7EF950–$7EF951` | 2 | `!CV_BTIME` | Time bonus (BCD `$100` units, multiple of `$0010`) |
| `$7EF952–$7EF953` | 2 | `!CV_BHIT` | No-hit bonus (BCD `$100` units, multiple of `$0010`) |
| `$7EF954–$7EF955` | 2 | `!CV_BSP` | Ordnance bonus (BCD `$100` units, multiple of `$0010`) |
| `$7EF956–$7EF957` | 2 | `!CV_BJET` | Bounty-kill bonus (BCD `$100` units, multiple of `$0010`) |
| `$7EF958–$7EF959` | 2 | `!CV_BTOT` | Total bonus money injected into `$0F06` (BCD, multiple of `$0010`) |
| `$7EF95A–$7EF95B` | 2 | `!CV_FRAME` | EX mission elapsed game-frame counter (16-bit) |
| `$7EF95C–$7EF95D` | 2 | `!CV_ENT` | Persistent rolling entropy accumulator across runs |
| `$7EF95E` | 1 | `!CV_PSTYLE` | Generated pillar style (`0..7`: height/width/gap descriptor index) |
| `$7EF95F` | 1 | `!CV_PGAP_T` | Generated gap top row (0 if solid pillar, else `15..18`) |
| `$7EF960` | 1 | `!CV_PGAP_H` | Generated gap height in tiles (0 if solid pillar, else `6..7`) |
| `$7EF961` | 1 | `!CV_PTOP` | Generated pillar top row (`11..19`) |
| `$7EF962` | 1 | `!CV_PWID` | Generated pillar width in tiles (`4..6`) |
| `$7EF963` | 1 | `!CV_PSEQ` | Active bounty schedule index (`0..5`) |
| `$7EF964–$7EF97B` | 24 | `!CV_BSCHED` | 6 procgen bounty jet slots × 4 B: `{frame_lo, frame_hi, y_px, side}` |
| `$7EF97C–$7EF983` | 8 | `!CV_BSLOTS` | Tracked enemy-pool slot offsets (low byte) of live bounty jets (max 2 live) |

---

## 3. Procedural Generation & Fairness Constraints

### Seeded 16-bit PRNG
- Algorithm: 16-bit xorshift798 (`x ^= x<<7; x ^= x>>9; x ^= x<<8`), full period 65,535, fast (~35 cycles on 65816).
- Seeding at EX stage init:
  - If `!CV_FORCE == $A5`: `seed = !CV_FSEED` (if 0, forced to 1).
  - Else: `seed = ((!CV_ENT + $9E37) ^ ($69<<8 | $6A) ^ ($009B<<8 | $009C)) | 1`, then saved back to `!CV_ENT` so consecutive runs never repeat even on identical boot timing.

### Hard Fairness / Passability Guarantees
Every generated EX layout MUST satisfy all constraints below (enforced by construction in the generator and checked across 64+ seeds by Lua unit tests):
1. **Over-top or threadable clearance**:
   - Playable vertical band in the canyon is rows `6..24` (HUD occupies rows `0..5`; solid canyon floor is rows `25..31`).
   - Player plane hitbox is ~24×12 px (3×2 tiles).
   - **Solid pillars** (no gap): `top_row >= 14` -> guarantees `>= 8` tiles (64 px) of clear airspace above the pillar top.
   - **Gapped pillars** (tall pillar with a threadable archway): `top_row` in `11..13`, `gap_top` in `15..18`, `gap_height >= 6` tiles (48 px, 4× player height), with `gap_top + gap_height <= 24` (above canyon floor). Guarantees both a generous threadable tunnel AND `>= 5` tiles over-top clearance.
2. **Horizontal reaction distance**:
   - Consecutive pillars separated by `>= 14` tiles (112 px, ~18 frames at 6 px/frame).
   - Pillars never overlap the cargo truck / turret zone (`worldX $0580–$0680`, screens 5–6).
3. **Sprite / scanline safety**:
   - Bounty schedule spawns 6 jets spaced by `160–240` game frames (2.6–4.0 s), Y in `$38–$98` (never inside HUD or canyon floor).
   - Hard runtime cap: **at most 2 bounty jets alive simultaneously**; if 2 are already active, the next scheduled spawn is skipped.

---

## 4. Scored Convoy & Rank System (Scheme B + C)

Base clear payout stays stock **$20,000 + 5,000 pts** (`$0200` / `$0050` BCD).
- **Timeout (`$B2 != 0`)**: stock `NO BONUS`, no rank.
- **Hold-SELECT skip (`!CV_SKIP == 1`)**: stock base **$20,000 + 5,000 pts** only; all bonuses = $0, no rank.
- **Legit clear (`$B2 == 0, !CV_SKIP == 0`)**: bonuses added into `$0F06` (money) and `$0F04` (pts) right after `$80:D09B` so the stock countdown animation pays them natively. All bonuses are multiples of `$0010` BCD ($1,000).

| Category | Metric | Bonus Money | Rank Points |
|---|---|---:|---:|
| **Time** | `$14F3 >= $28` (≥28s left) | `+$6,000` (`$0060`) | 3 |
| | `$14F3 >= $18` (≥18s left) | `+$4,000` (`$0040`) | 2 |
| | `$14F3 >= $08` (≥8s left) | `+$2,000` (`$0020`) | 1 |
| | `< 8s` left | `$0` | 0 |
| **No-Hit** | `0` hits (`!CV_HITS == 0`) | `+$4,000` (`$0040`) | 3 |
| | `1` hit (`!CV_HITS == 1`) | `+$2,000` (`$0020`) | 1 |
| | `>= 2` hits | `$0` | 0 |
| **Ordnance** | `>= 3` specials fired (`!CV_SP`) | `+$3,000` (`$0030`) | 2 |
| | `1–2` specials fired | `+$1,000` (`$0010`) | 1 |
| | `0` specials fired | `$0` | 0 |
| **Bounty Jets** | Per gold jet destroyed (cap 4) | `+$1,000` each (+`$300` on kill) | +1 if `>= 1` |

- **Rank thresholds** (max 9 pts): **S** (`>= 7`), **A** (`5–6`), **B** (`3–4`), **C** (`1–2`), **D** (`0`).
- **Results Screen Display**: draws `CONVOY RANK <S/A/B/C/D>` and `BONUS +$XX000` on BG3 via the stock `$0400` DMA text queue during `$80:D09E`, using the existing ASCII BG3 font.

---

## 5. Convoy Variants (Engine-Native Reuse)

| ID | Variant | Core Mechanic | Engine Pieces Reused | Phase |
|---:|---|---|---|---|
| 0 | **Canyon Run** | Classic 3 trucks + procgen varied/gapped pillars + gold bounty jets | Stock EX map, `$7F:4800`, `$7E:A000`, `02:CCC6` | Phase 1 |
| 1 | **Fleeing Convoy** | Trucks accelerate rightward once hit or after 15s; escaping offscreen ends run with partial pay ($6k/truck) | Cargo handler `04:C764` hook + `$0F06` partial payout | Phase 2 |
| 2 | **Night Raid** | Darkened moonlight CGRAM palette + brighter gold bounty jets + 2-pillar gap sequences | CGRAM palette tint in `$0800`, mutable `$C6` screen map | Phase 2 |
| 3 | **Escorted Convoy** | Heavy gunship/chopper mini-boss escorting trucks; destroying escort adds +$5k bonus | Existing enemy/mini-boss object template in bank `$02` | Phase 3 |
| 4 | **Air Convoy** | 3 mid-altitude transport planes instead of ground trucks; open sky + dense bounty escorts | Existing large-plane object handler + EX controller | Phase 3 |

---

## 6. Varied Obstacles & Threadable Gaps

- **Phase 1 (implemented now)**: At EX stage load (right after `$80:E6AA–$80:E71B` populates `$7F:0000` and `$7E:A000`), the procgen engine selects one of 8 procedural pillar archetypes (varying **height** from low 6-tile mounds to tall 14-tile spires, **width** 4–6 tiles, and **threadable mid-pillar gaps** of 6–7 tiles vertical opening), then:
  1. Rebuilds Screen `09` (`$7F:4800`) from the clean canyon backdrop (Screen `02`, `$7F:1000`) + rock pillar tiles (capped top, body columns, cleanly carved open archway for gaps).
  2. Rewrites the exact matching solid/passable bitmasks in `$7E:A000` at Screen X=4 and Screen X=7 (rows 11–24, cols 10–15).
- **Phase 2**: Redirect `$C6` to a 64-byte mutable screen map in low WRAM so screens X=2, 3, 4, 7, 8, 9 can each reference a distinct custom screen in `$7F:5000–$7F:8FFF`, enabling **multi-pillar gap sequences** (e.g., high-gap -> low-gap slalom) and **destructible rock caps** via special weapons (clearing `$7E:A000` bits + VRAM tiles on explosion).

---

## 7. Saki Debrief & Briefing Hooks

- `debrief.asm` already runs Commander Saki Vashtal's post-mission debrief on the war room after every stage clear (including `$AF = $09`).
- **Phase 1**: `debrief.asm` continues to work seamlessly alongside the results-screen convoy rank.
- **Phase 2**: Pass `!CV_RANK`, `!CV_VAR`, and `!CV_BKILL` into `debrief.asm` for convoy-specific Saki commentary lines (e.g., praising threaded gaps, gold bounty kills, or scolding an escaped truck) plus an optional pre-mission Saki convoy briefing line on the map screen.

---

## 8. Risks & Mitigations

| Risk | Severity | Mitigation |
|---|---|---|
| `$0F04/$0F06` BCD underflow in `00:D0C3` | High | Every bonus is strictly a multiple of `$0010` BCD ($1,000); clamped to `$0990` max. |
| OAM >32 sprites/scanline overflow | Medium | Hard cap of `<= 2` live bounty jets; spaced `>= 160` frames apart. |
| VBlank DMA budget on results screen | Medium | Write only 2 short BG3 text lines (`<= 24` tiles each) via `$0400` queue at `00:D09E`, staggered before countdown loop. |
| Power-on WRAM garbage (`UNS_RAM=Random`) | High | Guarded by `!CV_SIG = $C5` / `!CV_VER = $01`; all per-run counters zeroed explicitly on EX mission start. |
| Gamer difficulty (`$B0 = 3`) balance | Medium | All builds (normal, rumble, Gamer-forced rumble) tested; time/hit thresholds tuned for Gamer HP/damage and re-tunable via single ROM table in bank `$A0`. |
| Unpassable procgen pillar | High | Passability guaranteed by construction (`gap_height >= 6` or `top_row >= 14`) and verified across 64 seeds by automated Lua test. |

---

## 9. Phased Roadmap

- **Phase 1 (this branch, implemented & tested)**:
  1. Clean 2 MB FastROM expansion (`$FFD7 = $0B`, bank `$A0` code/data) across all DX builds.
  2. Seeded 16-bit PRNG with WRAM test override (`!CV_FORCE = $A5`).
  3. Scored convoy (time, no-hit, ordnance, bounty bonuses) + `CONVOY RANK S–D` on results screen; Hold-SELECT skip pays base $20k only.
  4. Gold-palette bounty jets spawned on a procgen schedule (cap 2 live, +$300 on kill + $1,000 end-of-mission bounty bonus each).
  5. Procgen varied-pillar & threadable-gap generator modifying `$7F:4800` + `$7E:A000` at EX stage load with strict passability constraints.
- **Phase 2**:
  1. Mutable `$C6` screen map using free `$7F:5000–$7F:8FFF` screens for 2–4 pillar **gap sequences**.
  2. **Fleeing Convoy** and **Night Raid** variants picked by procgen/campaign progress.
  3. Special-weapon obstacle destruction & multi-kill bonus hooks.
  4. Convoy-specific Saki debrief commentary lines using `!CV_RANK` / `!CV_VAR`.
- **Phase 3**:
  1. **Escorted Convoy** (mini-boss gunship) and **Air Convoy** (transport planes) variants.
  2. Pre-mission Saki convoy briefing.
  3. Real-hardware (SNES Jr / MiSTer) playtest balance pass with Carmelo.
---

## 6. Convoy Economy Pass (ENHANCED Mode Only)

Applies strictly when CONVOY = ENHANCED ($7EF837 = 2). SKIP (0) and STANDARD (1) preserve exact stock / prior behavior.

### Reverse-Engineered Stock Mechanics
- **Overworld map convoy scheduling ($84:D409)**:
  - $0F6A,x holds the destination stage index ($FF when destroyed or awaiting spawn); $0F24,x bit 6 ($40) hides/disables the slot.
  - At $84:D410, stock immediately spawns a new route whenever $0F6A,x == $FF (unless final phase $0F20 >= 3), guaranteeing a convoy every turn.
  - At $84:D4AE, when a truck reaches its destination base uncontested, stock sets $0F24,x |= $40 and jumps to $84:D417 with zero penalty.
- **EX death and lives ($84:E1B6 -> $84:E1EE -> $00:D4BB)**:
  - Stock EX already routes fatal DANGER hits ($1030 == 2) through $84:E1EE -> task $00:D4BB -> dec $F4 (decrements real lives, Game Over at 0). Dying was previously rare only because stock EX has 2 slow turrets, unarmed trucks, and low bullet damage.
- **Universal enemy template init ($83:FA2D, hook at $83:FA63)**:
  - Loads enemy HP from $83:B93D,x (-> $08) and collision/bullet damage from $83:B941,y (-> $0A) for every enemy in the game.
- **Stock aimed enemy bullets ($83:F9F1, $83:FD6C, $82:98DC)**:
  - $83:F9F1 allocates an enemy bullet slot ($1AC0-$1FC0); $83:FD6C computes the exact 32-direction aim angle from ($20,$22) to ($24,$26); $82:98DC drives the stock enemy projectile.

### What Changes in CONVOY = ENHANCED
1. **Non-guaranteed appearance ($84:D410 -> cv_map_spawn_roll)**: rolls rand8 from cv_rand16 (deterministic under !CV_FORCE = $A5 / !CV_FSEED) against campaign-weighted thresholds: **71.9%** early ($AE < 3), **57.0%** mid ($AE 3..5), **41.8%** late ($AE >= 6). Failed rolls withhold the convoy ($0F6A = $FF, $0F24 |= $40) until the next map turn.
2. **Enemy Resupplied consequence (!CV_RESUP = $7EF9F6)**:
   - Triggered by: uncontested map convoy arrival ($84:D4AE), EX clock timeout ($84:C668), Fleeing Convoy 0-kill escape, or ENHANCED Hold-SELECT skip/map-destroy.
   - Effect on the next non-EX stage ($83:FA63 -> cv_enemy_scale): every spawned enemy gets **+25% HP (min +1, cap $FF)** and **+1 collision/bullet damage (cap $0F)**.
   - Cleared on clearing that non-EX stage (debrief_mark_clear at $80:D310), with Saki debrief lines in asm/debrief.asm ('Convoy slipped through./Enemy forces resupplied.' and 'Resupplied garrison/broken. Well fought.').
3. **Lethality & real life loss**:
   - Tighter **35.00s** clock ($84:C643 -> cv_clock_init, vs stock 43.00s).
   - **+2 extra HP damage** per hit in EX (cv_hit -> reaches DANGER in 2-3 hits; dying in DANGER decrements $00F4 lives).
   - Stock EX turrets ($16C0/$1700) fire ~50% faster; live cargo trucks ($1500/$1540/$1580) fire aimed anti-air shots every 55 frames; Escort gunship ($1740) fires aimed shots every 38 frames.
4. **Harder variants & higher high-rank payouts**:
   - Early ($AE < 4): 25% Canyon, 37.5% Fleeing, 25% Night, 12.5% Escort. Late ($AE >= 4): 12.5% Fleeing, 25% Night, 37.5% Escort, 25% Air.
   - Rank-tier payout bonuses (!CV_BRANK): **S +$10,000**, **A +$6,000**, **B +$2,000**, **C/D $0** (on top of component bonuses and $20k base -> S rank pays ~$41k-$49k). Time bonuses for >=20s / >=14s / >=8s / >=3s remaining are $5,000 / $3,000 / $2,000 / $1,000.
5. **No free skip money in ENHANCED**:
   - In-mission Hold-SELECT skip ($8B:FFBF -> cv_skip_finish) and overworld map Hold-SELECT destroy (mc_pay_mode in $9D:F660+) pay **$0 (NO BONUS)** and set !CV_RESUP = 1. Both remain unchanged (+$20,000, no penalty) in SKIP and STANDARD.
6. **INF CASH default -> OFF**:
   - mc_cold and cash_get garbage-WRAM fallback in asm/mapcash.asm now default to OFF (1). MID GAME (0) and ALWAYS (2) remain selectable in OPTION MODE.

### WRAM Additions ($7EF9F6-$7EF9FF)
| Address | Name | Purpose |
|---|---|---|
| $7EF9F6 | !CV_RESUP | 1 = Enemy Resupplied active for next non-EX stage |
| $7EF9F7 | !CV_MAP_ROLL | Last overworld map appearance roll byte (0..255) |
| $7EF9F8 | !CV_MAP_OK | Last map roll result (1 = appeared, 0 = withheld) |
| $7EF9F9 | !CV_TRK_FCD | Cargo truck aimed-shot fire cooldown (frames) |
| $7EF9FA | !CV_RESUP_C | Cumulative Enemy Resupplied count (sat $FF) |
| $7EF9FB | !CV_ESC_FCD | Escort gunship aimed-shot fire cooldown (frames) |
| $7EF9FC-$7EF9FD | !CV_BRANK | 16-bit BCD rank-tier bonus ($0100/$0060/$0020/$0000) |
| $7EF9FE | !CV_RESWAS | 1 if just-cleared non-EX stage was resupplied (Saki debrief) |
| $7EF9FF | !CV_TRK_NXT | Rotating truck index (0..2) for aimed anti-air shots |

### Tunables (asm/convoy.asm)
All tunables live in one commented constants block at the top of asm/convoy.asm: !CV_APP_EARLY/MID/LATE, !CV_EX_CLOCK, !CV_EX_EXTRA_DMG, !CV_TURRET_ACCEL, !CV_TRK_FIRE_CD, !CV_ESC_FIRE_CD, !CV_BULLET_SPD, !CV_RESUP_HP_SH, !CV_RESUP_DMG, !CV_BRANK_S..D, and !CV_T4..T1_SEC/PAY.

### Tighter economy tuning
Rank bonuses S/A/B were reduced from $15k/$10k/$4k to $10k/$6k/$2k. The top two time bonuses dropped from $6k/$4k to $5k/$3k. Map appearance thresholds dropped from 192/154/115 to 184/146/107 (out of 256). Lethality and the resupplied penalty are unchanged. The affordability test decodes these values from the running ROM and models a convoy as the average of representative A ($34,000) and B ($27,000) clears, i.e. $30,500 (previously $34,000).
