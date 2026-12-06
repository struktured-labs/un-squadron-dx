# U.N. Squadron DX

Rumble support for *U.N. Squadron* (SNES, Capcom 1991), built on Vitor Vilela's
public **FastROM v1.0** patch, plus an optional "Gamer forced" difficulty lock.

This repository ships **patches only**. It does not include the original game or
the FastROM patch.

## Credits

- **Vitor Vilela** — FastROM patch that removes most of the original game's
  slowdown: [VitorVilela7/fastrom](https://github.com/VitorVilela7/fastrom)
  (U.N. Squadron patch v1.0, project release v1.40). Apply his patch first.
- **struktured labs** — rumble, the Gamer-forced option, build tools, and tests.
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

## Building from source

You need [Asar](https://github.com/RPGHacker/asar) 1.91 on your `PATH` (or set
`ASAR` to the binary), Python 3, and your own stock USA ROM.

```text
# place the stock ROM and Vitor's FastROM BPS (names may vary) in roms/:
#   roms/U.N. Squadron (USA).sfc
#   roms/fastrom-v1.0-vitorvilela.bps   # or un-squadron.bps; or pass --fastrom-bps
python3 tools/build.py
```

`build/` gets the patched ROMs (not committed). `patches/` gets the IPS/BPS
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
