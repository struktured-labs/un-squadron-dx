# State-Based McCoy Shop Dialogue

Adds Area 88-flavored, state-based shop dialogue for McCoy (the crooked, greedy, wisecracking quartermaster/arms dealer) in `asm/mccoy.asm`, assembled into every DX `opt` build right after `asm/quips.asm`.

## Hooks

| Address | Stock / Prior Bytes | Hook | Purpose |
|---|---|---|---|
| `$00:8A5D` | `JSL quip_cold` | `JSL mccoy_cold` | Cold boot: zero `$7EF830`–`$7EF83F`, chain to previous cold-boot hook |
| `$00:BD85`, `$00:BD9F` | `JSL quip_enter` | `JSL mccoy_enter` | Printer entry: activate pending McCoy script or clear flag, chain to previous |
| `$00:BDB7` | `JSL quip_ptr` | `JSL mccoy_ptr` | Printer pointer lookup: serve `mccoy_ptrs` when `!MC_FLAG != 0`, else chain |
| `$00:BDCD`..`$00:BF86` (11 sites) | `JSL quip_read` | `JSL mccoy_read` | Printer script byte read: Bank `$05` (scripts 1–28) or Bank `$0E` (29–32), else chain |
| `$00:B176` | `LDA #$01 / STA $AE` | `JSL mccoy_newgame` | New game: reset campaign McCoy counters (`$7EF830`–`$7EF836`) |
| `$00:B4B9` | `LDX $00D2 / LDA $8418,X` | `JSL mccoy_enter_shop` | Shop entry: reset per-visit counters (`!MC_VBUYS`, `!MC_RSTREAK`), keep pilot greeting |
| `$00:B50F` | `LDA #$36 / JSR $BD85` | `JSL mccoy_prompt` | Welcome prompt: warmth-tiered attitude (Cold / Warm / VIP) |
| `$00:B57B` | `LDA #$40 / JSR $BD85` | `JSL mccoy_buy_plane` | Plane purchase: `+2` buys, Tomcat (`$D3 == 2`) special vs general plane thanks |
| `$00:B6C6` | `LDA #$9A / JSR $BD85` | `JSL mccoy_buy_wpn` | Weapon purchase: `+1` buy, 3 warmth tiers × 4 rotating thanks lines |
| `$00:B6EB` | `LDA #$9E / JSR $BD85` | `JSL mccoy_sell_wpn` | Weapon sell/return: `-1` buy, `+1` return & streak, 3 rotating + escalated pissy line |
| `$00:B6FB` | `LDA #$92 / JSR $BD85` | `JSL mccoy_exit` | Exit / mission start: state-based farewell by performance, stage, plane, buys, pilot |

## WRAM State (`$7EF830`–`$7EF836`)

- `$7EF830` (`!MC_FLAG`): `0` = inactive, `$80 | n` = pending script `n` (`1..32`), `n` = active
- `$7EF831` (`!MC_BUYS`): net campaign purchase score (saturating `0..255`; weapon buy `+1`, plane buy `+2`, weapon return `-1`)
- `$7EF832` (`!MC_VBUYS`): net purchases in current shop visit (reset on shop entry)
- `$7EF833` (`!MC_RETURNS`): total weapon returns this campaign (saturating `0..255`)
- `$7EF834` (`!MC_RSTREAK`): consecutive returns without a purchase (reset on shop entry or any buy)
- `$7EF835` (`!MC_BUY_IDX`): rotating index (`& 3`) for weapon buy-thanks variety
- `$7EF836` (`!MC_RET_IDX`): rotating index (`0..2`) for buy-then-return pissy lines
- Read-only external state: `$00D2` (pilot: `0` Shin, `1` Mickey, `2` Greg), `$00D3` (plane: `2` = F-14D Tomcat), `$00AE` (BCD cleared-stage counter), `$00AF` (stage ID; `$09` = convoy), `$7EF825` (`!QPERF`: bit 0 = hit taken, bit 1 = reached 1 HP).

## Warmth Tiers

- **Tier 0 (Cold):** `!MC_BUYS` 0–2 — crooked, greedy, cash-only mercenary quartermaster.
- **Tier 1 (Warm):** `!MC_BUYS` 3–5 — wisecracking, happy to see a paying regular.
- **Tier 2 (VIP):** `!MC_BUYS` 6+ — grudging fondness for his favorite customer in Area 88.

## Exit / Mission-Start Priority (`$00:B6FB`)

1. **Danger** (`!QPERF` bit 1 set — reached 1 HP last stage)
2. **Flawless** (`!QPERF == 0` and `$AE >= $02` — 0 hits on last completed stage)
3. **Convoy** (`$AF == $09`)
4. **Late game / Project 4** (`$AE >= $07` BCD)
5. **F-14D Tomcat** (`$D3 == $02`, forked for Mickey `$D2 == 1` vs other pilots)
6. **Stingy / Window-shopper** (`!MC_BUYS == 0` and `!MC_VBUYS == 0`)
7. **VIP Spender** (`!MC_BUYS >= 6`)
8. **Pilot fallback** (`$D2`: `0` Shin, `1` Mickey, `2` Greg)

## Full Line Table (32 Scripts)

McCoy's speech bubble is mode-0 8px font (`[box vram=$5C74 w=10 h=10]`, max 10 chars/line). In this font, `:` renders as `?`.

| ID | Label | Category | Condition | Text (`:` = `?`) |
|---|---|---|---|---|
| 1 | `mc_p0` | Prompt (Cold) | MC_BUYS 0-2 | `//Got cash:/Pick a/plane.` |
| 2 | `mc_p1` | Prompt (Warm) | MC_BUYS 3-5 | `//My steady/buyer!/Pick one.` |
| 3 | `mc_p2` | Prompt (VIP) | MC_BUYS 6+ | `//Top VIP!/Best birds/for you!` |
| 4 | `mc_b00` | Buy (Cold 1) | MC_BUYS 1-2, idx%4==0 | `//Cash only./No/refunds!` |
| 5 | `mc_b01` | Buy (Cold 2) | MC_BUYS 1-2, idx%4==1 | `//Fell off a/truck./Yours now!` |
| 6 | `mc_b02` | Buy (Cold 3) | MC_BUYS 1-2, idx%4==2 | `//Sold! No/warranty/up there.` |
| 7 | `mc_b03` | Buy (Cold 4) | MC_BUYS 1-2, idx%4==3 | `//Pleasure/robbing/ya!` |
| 8 | `mc_b10` | Buy (Warm 1) | MC_BUYS 3-5, idx%4==0 | `//Now we're/talking/business!` |
| 9 | `mc_b11` | Buy (Warm 2) | MC_BUYS 3-5, idx%4==1 | `//Good eye!/Fresh off/the crate.` |
| 10 | `mc_b12` | Buy (Warm 3) | MC_BUYS 3-5, idx%4==2 | `//Keep that/cash/flowing!` |
| 11 | `mc_b13` | Buy (Warm 4) | MC_BUYS 3-5, idx%4==3 | `//My best/junk, just/for you!` |
| 12 | `mc_b20` | Buy (VIP 1) | MC_BUYS 6+, idx%4==0 | `//VIP rate!/Still full/price.` |
| 13 | `mc_b21` | Buy (VIP 2) | MC_BUYS 6+, idx%4==1 | `//Best buyer/in Area 88/Don't die.` |
| 14 | `mc_b22` | Buy (VIP 3) | MC_BUYS 6+, idx%4==2 | `//Saved the/good stuff/for ya!` |
| 15 | `mc_b23` | Buy (VIP 4) | MC_BUYS 6+, idx%4==3 | `//You pay/my rent,/ace!` |
| 16 | `mc_pl0` | Plane Buy | $D3 != 2 | `/Big sale!//Don't/scratch/my paint!` |
| 17 | `mc_pl1` | Plane (Tomcat) | $D3 == 2 (F-14D) | `/A Tomcat!//Cost me a/fortune to/smuggle!` |
| 18 | `mc_r0` | Return 1 | RSTREAK==1, RET%3==0 | `//No refunds/next time,/pal!` |
| 19 | `mc_r1` | Return 2 | RSTREAK==1, RET%3==1 | `//Think this/is a/rental/shop:!` |
| 20 | `mc_r2` | Return 3 | RSTREAK==1, RET%3==2 | `//Quit/wasting/my time!` |
| 21 | `mc_r3` | Return (Esc) | RSTREAK >= 2 | `//Touch it/again and/I charge/you rent!` |
| 22 | `mc_x0` | Exit (Danger) | QPERF bit1 set (1 HP) | `/One HP/last run://Buy armor/next time!` |
| 23 | `mc_x1` | Exit (Flawless) | QPERF==0 & $AE >= 2 | `/Zero hits/last run!//Bad for my/repairs!` |
| 24 | `mc_x2` | Exit (Convoy) | $AF == $09 | `/Convoy/raid://Bring me/the loot!` |
| 25 | `mc_x3` | Exit (Late) | $AE >= $07 (Project 4) | `/Project 4://Survive so/you can/pay me!` |
| 26 | `mc_x4` | Exit (M+Tomcat) | $D2==1 & $D3==2 | `/Mickey in/a Tomcat!//Worth/every/dime!` |
| 27 | `mc_x5` | Exit (Tomcat) | $D2!=1 & $D3==2 | `/Nice/Tomcat!//Don't/wreck it!` |
| 28 | `mc_x6` | Exit (Stingy) | MC_BUYS==0 & VBUYS==0 | `/No sale://Cheapskate/Good luck!` |
| 29 | `mc_x7` | Exit (VIP) | MC_BUYS >= 6 | `/Come back/in one/piece, my/goldmine!` |
| 30 | `mc_x8` | Exit (Shin) | $D2 == 0 fallback | `/Fly safe,/Shin.//Pay off/that debt!` |
| 31 | `mc_x9` | Exit (Mickey) | $D2 == 1 fallback | `/Give 'em/hell,/Mickey!` |
| 32 | `mc_x10` | Exit (Greg) | $D2 == 2 fallback | `/Cash up/front next/time,/Greg!` |

## ROM Layout

- Code: Bank `$05` `$85:EE20`–`$85:EFFF` (zero padding after `quips.asm` code)
- Pointer table: Bank `$05` `$85:FF80`–`$85:FFBF` (64 bytes in Bank `$05` tail)
- Scripts 1–28: Bank `$05` `$85:DE56`–`$85:DFFF`, `$85:E254`–`$85:E3FF`, `$85:E692`–`$85:E7FF`, `$85:FFC0`–`$85:FFFF`
- Scripts 29–32: Bank `$0E` `$8E:BCA2`–`$8E:BD7F` (zero padding after `quips.asm` story scripts)

