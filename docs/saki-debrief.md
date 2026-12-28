# Commander Saki Vashtal — Post-Mission Debriefing Spec

## Overview
After a stage clear, once the pilot quip and the Mode 7 plane showcase animation finish and fade out (`$00:D301`–`$00:D317`), the game returns to the Area 88 war-room / world-map screen (`$00:B1CE`) where Lieutenant Colonel Saki Vashtal's portrait and briefing box are already loaded.

This feature inserts a state-based post-mission debriefing from Commander Saki right after the war-room fades in (`$00:B2EA`), awarding a letter grade (`S`, `A`, `B`, `C`, or `D`) and three short commentary blocks reflecting fight performance, pilot/plane/stage progress, and McCoy shop activity before the mission.

## Hook Points

| Address | Stock / Prior DX Instruction | Hook Action |
|---|---|---|
| `$00:8A5D` | `JSL quip_cold` (`asm/quips.asm`) | Chained via `debrief_cold`: clears `$7EF826`–`$7EF82D`, then `JML`s to prior `quip_cold`. |
| `$04:DF14` | `JSL quip_stage` (`asm/quips.asm`) | Chained via `debrief_stage`: clears `!DHITS` (`$7EF82C`), then `JML`s to prior `quip_stage`. |
| `$04:E1D5` | `JSL quip_hit` or `JSL quip_hit_rumble` | Chained via `debrief_hit`: increments `!DHITS` (`$7EF82C`, saturated at `$FF`), then `JML`s to prior hit handler. Works in both rumble and non-rumble `opt` builds. |
| `$00:B478` | `LDX #$0A / LDA #$FF` (McCoy shop entry) | `JSL debrief_shop_enter`: clears McCoy shop tracker (`$7EF828`–`$7EF82B`) on shop entry, runs displaced `LDX #$0A / LDA #$FF`. |
| `$00:B9F3` | `REP #$20 / SED / SEC / LDA $D7` (shop buy) | `JSL debrief_shop_buy`: adds 3-byte BCD price (`$84F0,Y` / `$84F2,Y`) to `!DBUY_LO/HI` (saturated at `$9999`), increments `!DBUY_CNT`, runs displaced `REP #$20 / SED / SEC / LDA $D7`. |
| `$00:BA0A` | `REP #$20 / SED / CLC / LDA $D7` (shop sell) | `JSL debrief_shop_sell`: increments `!DSELL_CNT` (saturated at `$FF`), runs displaced `REP #$20 / SED / CLC / LDA $D7`. |
| `$00:D310` | `LDA #$B1 / XBA / LDA #$CE` (spawn `$B1CE` after plane showcase fade-out) | `JSL debrief_mark_clear`: sets `!DPEND = 1`, runs displaced `LDA #$B1 / XBA / LDA #$CE`. Only real stage clears pass here; new game (`$00:B178`), continue (`$00:B224`), and overworld convoy-skip (`asm/mapcash.asm`) do not. |
| `$00:B2EA` | `LDA $0F21 / BNE $B347` (war-room right after fade-in) | `JSR debrief_tramp` (bank-0 trampoline at `$80:FFA0` -> `JSL debrief_run`): if `!DPEND != 0`, runs Saki's debrief with talking animation (`$B414`), waits for A/B/Start/Y (after 24-frame guard) or 480-frame timeout, restores the stock prompt (`M21` `$2A` or bandit `M20` `$28`), clears the shop tracker, then resumes with `LDA $0F21`. |
| `$00:BD85`, `$00:BD9F` | `JSL quip_enter` | Chained via `debrief_enter`: promotes `!DFLAG` `$81 -> $01` or clears `!DFLAG`, then `JML`s to prior `quip_enter`. |
| `$00:BDB7` | `JSL quip_ptr` | Chained via `debrief_ptr`: if `!DFLAG != 0`, returns `#$0000` (16-bit A); else `JML`s to prior `quip_ptr`. |
| `$00:BDCD` (+ 10 printer read sites) | `JSL quip_read` | Chained via `debrief_read`: if `!DFLAG != 0`, reads `$7EF840,X`; else `JML`s to prior `quip_read`. |

### Project 4 (Stage `$AF == $07`)
In stock ROM, `$00:D203` detects `$AF == $07` and jumps directly to the ending sequence (`$00:D621`), skipping both the pilot quip and the war-room return (`$00:B1CE`). The debrief preserves this behavior: once Project 4 is destroyed, the war is over and the game transitions directly to the ending.

## WRAM Allocation (DX Private WRAM `$7EF800`–`$7EFFCF`)

| Address | Symbol | Purpose |
|---|---|---|
| `$7EF823`–`$7EF824` | `!QFLAG` (+1) | Existing `asm/quips.asm` flag and tier scratch (unchanged). |
| `$7EF825` | `!QPERF` | Existing fight tracker: bit 0 = hit taken, bit 1 = reached 1 HP. |
| `$7EF826` | `!DFLAG` | Debrief text printer flag: `0` = inactive, `$81` = pending, `$01` = active. |
| `$7EF827` | `!DPEND` | Debrief pending flag: set to `1` at `$00:D310` on real stage clear, cleared when debrief runs. |
| `$7EF828`–`$7EF829` | `!DBUY_LO/HI` | 16-bit BCD total spent at McCoy's shop in units of `$100` (e.g. `$0300` = `$30,000`), saturated at `$9999`. |
| `$7EF82A` | `!DBUY_CNT` | Count of buy transactions during last McCoy shop visit (saturated at `$FF`). |
| `$7EF82B` | `!DSELL_CNT` | Count of sell transactions during last McCoy shop visit (saturated at `$FF`). |
| `$7EF82C` | `!DHITS` | Player hit count during the last stage (saturated at `$FF`). |
| `$7EF82D` | `!DGRADE` | Computed grade index: `0`=`S`, `1`=`A`, `2`=`B`, `3`=`C`, `4`=`D`. |
| `$7EF840`–`$7EF93F` | `!DBUF` | 256-byte dynamic script buffer composed for the stock text printer. |

## Grade Formula

Inputs: `!QPERF` (`$7EF825`: bit 0 = hit taken, bit 1 = reached 1 HP) and `!DHITS` (`$7EF82C`: total hits taken in the stage).

| Grade | Index | Condition |
|---|---|---|
| **S** | 0 | `(!QPERF & $01) == 0` (0 hits taken — Flawless) |
| **A** | 1 | `(!QPERF & $02) == 0` and `!DHITS <= 2` (1–2 hits, never reached 1 HP) |
| **B** | 2 | `(!QPERF & $02) == 0` and `!DHITS <= 5` (3–5 hits, never reached 1 HP) |
| **C** | 3 | `(!QPERF & $02) == 0` and `!DHITS >= 6`, **or** `(!QPERF & $02) != 0` and `!DHITS <= 7` |
| **D** | 4 | `(!QPERF & $02) != 0` and `!DHITS >= 8` (reached 1 HP and took heavy punishment) |

## Dialogue Table Structure

The debrief script is dynamically composed into `!DBUF` (`$7EF840+`) using the stock war-room text boxes:
- **Clear BG3 prompt** (`<00 A9 4E 16 04>`), then **Saki main briefing box** (`<00 69 5A 16 08>`, 22×8, 8×8 font `<05 00>`, white `<03 24>`, speed `<04 01>`):
  - Row 0: `AREA 88   GRADE <S|A|B|C|D>`
  - Row 1: blank
  - Rows 2–3: Block 1 (grade & performance verdict)
  - Rows 4–5: Block 2 (pilot / plane / stage modifier)
  - Rows 6–7: Block 3 (McCoy shop modifier)
  Total = 8 rows exact. Every line is strictly `<= 21` ASCII characters (within the 22-character box width).

### Block 1 — Grade & Performance Verdict (5 entries)

| Grade | Line 1 | Line 2 |
|---|---|---|
| **S** | `Flawless sortie.` | `Clean airframe. Rare.` |
| **A** | `Disciplined flying.` | `Minimal repair cost.` |
| **B** | `Objective met.` | `Tighten your defense.` |
| **C** | `Sloppy work up there.` | `Mechanics will bill.` |
| **D** | `Limped back alive.` | `Area 88 needs pilots.` |

### Block 2 — Pilot / Plane / Stage Modifier (9 entries)

Note: `$00:D322` increments BCD `$AE` after `$00:D310` (except on convoy `$AF == $09`), so by the time `$00:B2EA` runs, `$AE >= $07` corresponds to 6 or more non-convoy stages cleared (late war).

| Priority / Condition | Line 1 | Line 2 |
|---|---|---|
| Convoy (`$AF == $09`) | `Supply line severed.` | `Project 4 feels that.` |
| Late war (`$AE >= $07`), Shin (`$D2 == 0`) | `Contract nears its` | `end. Stay sharp, Shin` |
| Late war (`$AE >= $07`), Mickey (`$D2 == 1`), F-14D (`$D3 == 2`) | `That Tomcat earns its` | `keep against them.` |
| Late war (`$AE >= $07`), Mickey (`$D2 == 1`), other plane | `Project 4 closes in.` | `Keep your nerve.` |
| Late war (`$AE >= $07`), Greg (`$D2 == 2`) | `Heavy war, Greg.` | `Aslan pays survivors.` |
| Early/Mid (`$AE < $07`), Shin (`$D2 == 0`) | `Fly for your buyout,` | `Shin. Not for glory.` |
| Early/Mid (`$AE < $07`), Mickey (`$D2 == 1`), F-14D (`$D3 == 2`) | `Fine work in the` | `Tomcat, Simon.` |
| Early/Mid (`$AE < $07`), Mickey (`$D2 == 1`), other plane | `Keep it sharp, Simon.` | `Airframes cost gold.` |
| Early/Mid (`$AE < $07`), Greg (`$D2 == 2`) | `Steady work, Gates.` | `Results earn pay.` |

### Block 3 — McCoy Shop Modifier (4 entries)

| Priority / Condition | Line 1 | Line 2 |
|---|---|---|
| Heavy spend (`!DBUY_HI >= #$03`, i.e. `>= $30,000`) | `Steep tab at McCoy's.` | `Make that gear count.` |
| Sold ordnance (`!DSELL_CNT > 0`) | `Selling back to McCoy` | `is your call, pilot.` |
| Flew lean (`!DBUY_CNT == 0 && !DSELL_CNT == 0`) | `No McCoy tab today.` | `Lean sorties save us.` |
| Standard loadout (`!DBUY_CNT > 0`, `< $30,000`, no sales) | `McCoy's tab logged.` | `Fair spend for war.` |

## ROM Placement (Verified-Unused Regions)
- `$80:FFA0`–`$80:FFBF` (32 B): Bank-0 trampoline for calling bank-0 routines (`$BD85`, `$81B0`, `$BB40`, `$BB3E`, `$81CA`) from bank `$9F`.
- `$9F:F600`–`$9F:FFFF` (2,560 B verified-unused Capcom tail pad, byte-for-byte identical to `$9D:F535`–`$FFFF`): Contiguous FastROM block holding all debrief hooks, war-room runner, grade calculator, dynamic script composer, pointer tables, and all 18 text fragments. Completely disjoint from `asm/quips.asm` and `asm/mccoy.asm`.
