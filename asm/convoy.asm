;; U.N. Squadron DX — Convoy Side-Mission Overhaul (Phase 2)
;; Lives in expanded 2 MB FastROM bank $A0 ($A0:8000+), with minimal hooks in banks $80/$83/$84.
;; Phase 2 adds:
;;   - Campaign-weighted procgen variants (0=Canyon Run, 1=Fleeing Convoy, 2=Night Raid) + test override
;;   - Multi-pillar 2-3 slot gap sequences using unused BG1 screens 10-12 ($7F:5000-$7F:67FF) + WRAM BG1 map
;;   - Special-Mastery bonus (trucks/multi-kills/targets destroyed with specials; no ammo penalty)
;;   - Fleeing Convoy truck acceleration, offscreen escape, prorated payouts ($6k/$12k/$20k), and rank caps (D/C)
;;   - Night Raid CGRAM twilight/midnight palette transform with bright HUD & gold bounty jets
lorom

;; ================= WRAM ($7EF940-$7EF9EF, disjoint from rumble/lrsel/cargoskip/quips/mccoy/debrief) =================
!CV_SIG      = $7EF940      ; $C5 signature (guards power-on WRAM garbage)
!CV_VER      = $7EF941      ; $03 struct version (Phase 3)
!CV_SEED     = $7EF942      ; 16-bit active seed for this EX run
!CV_RNG      = $7EF944      ; 16-bit xorshift798 PRNG state
!CV_FORCE    = $7EF946      ; $A5 = use !CV_FSEED instead of live entropy
!CV_FSEED    = $7EF947      ; 16-bit forced seed
!CV_VAR      = $7EF949      ; active variant: 0=Canyon, 1=Fleeing, 2=Night, 3=Escort, 4=Air
!CV_HITS     = $7EF94A      ; player hits taken in EX (sat $FF)
!CV_SP       = $7EF94B      ; special weapons fired in EX (sat $FF)
!CV_BKILL    = $7EF94C      ; bounty jets destroyed in EX
!CV_BSPWN    = $7EF94D      ; bounty jets spawned in EX
!CV_LEGIT    = $7EF94E      ; 1 if cleared via legit kill / partial flee clear, 0 if skip/timeout
!CV_RANK     = $7EF94F      ; 0=S, 1=A, 2=B, 3=C, 4=D, $FF=none/skip/timeout
!CV_BTIME    = $7EF950      ; 16-bit BCD time bonus ($100 units, mult of $10)
!CV_BHIT     = $7EF952      ; 16-bit BCD no-hit bonus
!CV_BSP      = $7EF954      ; 16-bit BCD special-mastery bonus
!CV_BJET     = $7EF956      ; 16-bit BCD bounty-kill bonus
!CV_BTOT     = $7EF958      ; 16-bit BCD total bonus money added to $0F06
!CV_FRAME    = $7EF95A      ; 16-bit EX elapsed game frames
!CV_ENT      = $7EF95C      ; 16-bit persistent rolling entropy across runs
!CV_PSTYLE   = $7EF95E      ; slot 0 pillar style index (0..11)
!CV_PGAP_T   = $7EF95F      ; slot 0 gap top row (0 if solid, else 12..19)
!CV_PGAP_H   = $7EF960      ; slot 0 gap height in tiles (0 if solid, else 6..7)
!CV_PTOP     = $7EF961      ; slot 0 pillar top row (10..20)
!CV_PWID     = $7EF962      ; slot 0 pillar width in tiles (4/6/8)
!CV_PSEQ     = $7EF963      ; next bounty schedule entry index (0..6)
!CV_BSCHED   = $7EF964      ; 6 entries x 4 bytes: {frame_lo, frame_hi, y_px, side} ($7EF964-$7EF97B)
!CV_BSLOTS   = $7EF97C      ; 2 x 16-bit live bounty enemy slot addrs ($7EF97C-$7EF97F)
!CV_TMP0     = $7EF980      ; 16-bit scratch
!CV_TMP1     = $7EF982      ; 16-bit scratch
!CV_TMP2     = $7EF984      ; 16-bit scratch
!CV_TMP3     = $7EF986      ; 16-bit scratch

;; Phase 2 fields ($7EF988-$7EF9EF)
!CV_FVAR_EN  = $7EF988      ; $A5 = force variant to !CV_FVAR (deterministic tests)
!CV_FVAR     = $7EF989      ; forced variant ID (0..2)
!CV_SP_WIN   = $7EF98A      ; frames remaining in active special-weapon window (0..90)
!CV_SP_TRK   = $7EF98B      ; trucks killed during special-weapon window (0..3)
!CV_SP_MULTI = $7EF98C      ; multi-kills scored with a single special (0..$FF)
!CV_SP_TARGS = $7EF98D      ; total targets/trucks/bounties killed with specials (0..$FF)
!CV_SP_SHK   = $7EF98E      ; kills scored by current special shot
!CV_TRK_KILL = $7EF98F      ; trucks destroyed (0..3)
!CV_TRK_ESC  = $7EF990      ; trucks escaped in Fleeing Convoy (0..3)
!CV_TRK_SEEN = $7EF991      ; bitmask (bits 0..2) of trucks seen on screen
!CV_NIGHT_AP = $7EF992      ; 1 once Night Raid palette has been applied
!CV_PCOUNT   = $7EF993      ; pillar count for this run (2 or 3)
!CV_PINFO    = $7EF994      ; 3 slots x 8 bytes ($7EF994-$7EF9AB):
                            ;   +0 screenX, +1 bgScreen (10..12), +2 styleIdx, +3 topRow,
                            ;   +4 gapTop, +5 gapH, +6 colStart, +7 width
!CV_SLOT_I   = $7EF9AC      ; loop scratch: current pillar slot index (0..2)
!CV_SLOT_OFF = $7EF9AD      ; loop scratch: slot * 8
!CV_BASE_M   = $7EF9AE      ; 16-bit BCD base money ($0200, $0120, or $0060)
!CV_BGMAP    = $7EF9B0      ; 64-byte writable WRAM copy of EX BG1 screen map ($7EF9B0-$7EF9EF)
!CV_ESC_INIT = $7EF9F0      ; 1 once Escorted Convoy gunship spawned
!CV_ESC_KILL = $7EF9F1      ; 1 if Escort gunship destroyed (+$3k, +2 rank pts)
!CV_AIR_INIT = $7EF9F2      ; 1 once Air Convoy transports transformed
!CV_BESC     = $7EF9F3      ; 16-bit BCD escort-kill bonus ($0000 or $0030)
!CV_SAKI_ST  = $7EF9F5      ; pre-mission Saki callout state: 0=pending, 1=shown, 2=cleared

;; Convoy Economy fields ($7EF9F6-$7EF9FF)
!CV_RESUP    = $7EF9F6      ; 1 = Enemy Resupplied active for next non-EX stage, 0 = normal
!CV_MAP_ROLL = $7EF9F7      ; last overworld map convoy appearance roll byte (0..255)
!CV_MAP_OK   = $7EF9F8      ; last map roll outcome: 1 = convoy appeared, 0 = withheld
!CV_TRK_FCD  = $7EF9F9      ; cargo truck aimed-shot fire cooldown (frames)
!CV_RESUP_C  = $7EF9FA      ; cumulative Enemy Resupplied triggers (sat $FF)
!CV_ESC_FCD  = $7EF9FB      ; escort gunship aimed-shot fire cooldown (frames)
!CV_BRANK    = $7EF9FC      ; 16-bit BCD rank-tier bonus ($7EF9FC-$7EF9FD)
!CV_RESWAS   = $7EF9FE      ; 1 if just-cleared non-EX stage was resupplied (for Saki debrief)
!CV_TRK_NXT  = $7EF9FF      ; rotating truck index (0..2) for aimed anti-air shots

;; ================= Convoy Economy Tunables (ENHANCED mode only) =================
;; Map convoy appearance probability (0..255 threshold; convoy spawns iff rand8 < threshold)
!CV_APP_EARLY    = 192      ; $AE < 3  (early campaign): 192/256 = 75.0%
!CV_APP_MID      = 154      ; $AE 3..5 (mid campaign):   154/256 = 60.2%
!CV_APP_LATE     = 115      ; $AE >= 6 (late campaign):  115/256 = 44.9%

;; EX stage clock (BCD seconds; stock/SKIP/STANDARD = $43 = 43.00s)
!CV_EX_CLOCK     = $35      ; 35.00s tighter clock in ENHANCED

;; EX lethality (ENHANCED only; dying in EX costs a real life via $84:E1EE -> $00:D4BB -> dec $F4)
!CV_EX_EXTRA_DMG = 2        ; extra HP subtracted per hit in EX (reaches DANGER in 2-3 hits)
!CV_TURRET_ACCEL = 1        ; frame mask: every (mask+1)=2 frames, dec turret cooldown extra 1 (~50% faster)
!CV_TRK_FIRE_CD  = 55       ; frames between live cargo truck aimed anti-air shots (~0.92s)
!CV_ESC_FIRE_CD  = 38       ; frames between Escort gunship aimed shots (~0.63s)
!CV_BULLET_SPD   = $0120    ; initial speed of truck/escort aimed bullets (stock turret = $0100)

;; Enemy Resupplied penalty (next non-EX stage after missed/escaped/timed-out/skipped convoy)
!CV_RESUP_HP_SH  = 2        ; enemy HP boost = hp + max(1, hp >> 2) (+25% HP, min +1, cap $FF)
!CV_RESUP_DMG    = 1        ; +1 enemy collision/bullet damage (cap $0F)

;; High-rank payout bonuses (BCD $100 units, multiples of $0010 = $1,000)
!CV_BRANK_S      = $0150    ; +$15,000 extra for S rank
!CV_BRANK_A      = $0100    ; +$10,000 extra for A rank
!CV_BRANK_B      = $0040    ; +$4,000  extra for B rank
!CV_BRANK_C      = $0000    ; +$0      for C rank
!CV_BRANK_D      = $0000    ; +$0      for D rank

;; Time bonus thresholds for 35s clock (BCD seconds remaining) & payouts (BCD $100 units)
!CV_T4_SEC       = $20      ; >= 20s left (cleared in <=15s) -> +4 rank pts, $6,000
!CV_T3_SEC       = $14      ; >= 14s left                    -> +3 rank pts, $4,000
!CV_T2_SEC       = $08      ; >= 8s left                     -> +2 rank pts, $2,000
!CV_T1_SEC       = $03      ; >= 3s left                     -> +1 rank pt,  $1,000
!CV_T4_PAY       = $0060
!CV_T3_PAY       = $0040
!CV_T2_PAY       = $0020
!CV_T1_PAY       = $0010

;; CONVOY option (OPTION MODE row, stored with the other DX options by asm/mapcash.asm)
!CVOPT       = $7EF837      ; 0 = SKIP, 1 = STANDARD, 2 = ENHANCED
!CVOPT_SIG   = $7EF838      ; $D3 when the value is valid

;; Capture existing hook targets BEFORE overwriting
!PREV_COLD = read3($008A5E)
!PREV_HIT  = read3($04E1D6)

;; ================= Hooks =================

;; 1. Cold boot chain ($80:8A5D)
assert read1($008A5D) == $22, "convoy: $00:8A5D is not JSL"
org $808A5D
    jsl cv_cold

;; 2. Stage map-load complete ($80:E71B: sep #$30 / lda $AF / cmp #$0A -> 6 bytes)
assert read1($00E71B) == $E2 && read1($00E71C) == $30 && read1($00E71D) == $A5 && read1($00E71E) == $AF && read1($00E71F) == $C9 && read1($00E720) == $0A, "convoy: unexpected bytes at $00:E71B"
org $80E71B
    jsl cv_stage_init
    nop : nop

;; 3. Player hit chain ($84:E1D5)
assert read1($04E1D5) == $22, "convoy: $04:E1D5 is not JSL"
org $84E1D5
    jsl cv_hit

;; 4. Special weapon fire chain ($84:E7BC) - handles both rumble (JSL) and non-rumble (stock LDX/DEC)
if read1($04E7BC) == $22
    !PREV_SP = read3($04E7BD)
    !HAS_RUMBLE_SP = 1
    org $84E7BC
        jsl cv_special
elseif read1($04E7BC) == $AE
    assert read1($04E7BD) == $F5 && read1($04E7BE) == $00 && read1($04E7BF) == $DE && read1($04E7C0) == $DD && read1($04E7C1) == $00, "convoy: unexpected bytes at $04:E7BC"
    !HAS_RUMBLE_SP = 0
    org $84E7BC
        jsl cv_special
        nop : nop
else
    assert 0, "convoy: $04:E7BC is neither stock nor rumble hook"
endif

;; 5. EX controller per-frame tick ($84:C652: rep #$20 / sec / sed / lda $31 -> 6 bytes)
assert read1($04C652) == $C2 && read1($04C653) == $20 && read1($04C654) == $38 && read1($04C655) == $F8 && read1($04C656) == $A5 && read1($04C657) == $31, "convoy: unexpected bytes at $04:C652"
org $84C652
    jsl cv_ex_tick
    nop : nop

;; 6. Money reward queue ($83:FE30: php / sep #$30 / ldx $00C4 -> 6 bytes)
assert read1($03FE30) == $08 && read1($03FE31) == $E2 && read1($03FE32) == $30 && read1($03FE33) == $AE && read1($03FE34) == $C4 && read1($03FE35) == $00, "convoy: unexpected bytes at $03:FE30"
org $83FE30
    jml cv_money_q
    nop : nop

;; 7. Results screen bonus & rank ($80:D09E: sep #$20 / ldy #$08 -> 4 bytes)
assert read1($00D09E) == $E2 && read1($00D09F) == $20 && read1($00D0A0) == $A0 && read1($00D0A1) == $08, "convoy: unexpected bytes at $00:D09E"
org $80D09E
    jsl cv_results

;; 8. Legit cargo-kill decrement ($84:C793: sep #$20 / dec $14F0 -> 5 bytes)
assert read1($04C793) == $E2 && read1($04C794) == $20 && read1($04C795) == $CE && read1($04C796) == $F0 && read1($04C797) == $14, "convoy: unexpected bytes at $04:C793"
org $84C793
    jsl cv_cargo_dec
    nop

;; 9. All 9 BG1 Screen Map lookups (lda ($C6),y / asl / asl / asl -> 5 bytes each)
assert read1($00E7FA) == $B1 && read1($00E7FB) == $C6 && read1($00E7FC) == $0A && read1($00E7FD) == $0A && read1($00E7FE) == $0A, "convoy: unexpected bytes at $80E7FA"
org $80E7FA
    jsl cv_bgmap_read
    nop
assert read1($03F370) == $B1 && read1($03F371) == $C6 && read1($03F372) == $0A && read1($03F373) == $0A && read1($03F374) == $0A, "convoy: unexpected bytes at $83F370"
org $83F370
    jsl cv_bgmap_read
    nop
assert read1($03F3F1) == $B1 && read1($03F3F2) == $C6 && read1($03F3F3) == $0A && read1($03F3F4) == $0A && read1($03F3F5) == $0A, "convoy: unexpected bytes at $83F3F1"
org $83F3F1
    jsl cv_bgmap_read
    nop
assert read1($03F48A) == $B1 && read1($03F48B) == $C6 && read1($03F48C) == $0A && read1($03F48D) == $0A && read1($03F48E) == $0A, "convoy: unexpected bytes at $83F48A"
org $83F48A
    jsl cv_bgmap_read
    nop
assert read1($03F4E5) == $B1 && read1($03F4E6) == $C6 && read1($03F4E7) == $0A && read1($03F4E8) == $0A && read1($03F4E9) == $0A, "convoy: unexpected bytes at $83F4E5"
org $83F4E5
    jsl cv_bgmap_read
    nop
assert read1($03F575) == $B1 && read1($03F576) == $C6 && read1($03F577) == $0A && read1($03F578) == $0A && read1($03F579) == $0A, "convoy: unexpected bytes at $83F575"
org $83F575
    jsl cv_bgmap_read
    nop
assert read1($03F5C0) == $B1 && read1($03F5C1) == $C6 && read1($03F5C2) == $0A && read1($03F5C3) == $0A && read1($03F5C4) == $0A, "convoy: unexpected bytes at $83F5C0"
org $83F5C0
    jsl cv_bgmap_read
    nop
assert read1($03F5FE) == $B1 && read1($03F5FF) == $C6 && read1($03F600) == $0A && read1($03F601) == $0A && read1($03F602) == $0A, "convoy: unexpected bytes at $83F5FE"
org $83F5FE
    jsl cv_bgmap_read
    nop
assert read1($03FEA5) == $B1 && read1($03FEA6) == $C6 && read1($03FEA7) == $0A && read1($03FEA8) == $0A && read1($03FEA9) == $0A, "convoy: unexpected bytes at $83FEA5"
org $83FEA5
    jsl cv_bgmap_read
    nop

;; 10. EX clock init ($84:C643: sep #$20 / lda #$43 / sta $33 / rtl -> 7 bytes)
assert read1($04C643) == $E2 && read1($04C644) == $20 && read1($04C645) == $A9 && read1($04C646) == $43 && read1($04C647) == $85 && read1($04C648) == $33 && read1($04C649) == $6B, "convoy: unexpected bytes at $84:C643"
org $84C643
    jsl cv_clock_init
    nop : nop
    rtl

;; 11. EX clock expiry ($84:C668: lda #$88 / sta $00AB / sta $00B2 -> 8 bytes)
assert read1($04C668) == $A9 && read1($04C669) == $88 && read1($04C66A) == $8D && read1($04C66B) == $AB && read1($04C66C) == $00 && read1($04C66D) == $8D && read1($04C66E) == $B2 && read1($04C66F) == $00, "convoy: unexpected bytes at $84:C668"
org $84C668
    jsl cv_clock_expire
    nop : nop : nop : nop

;; 12. Overworld map convoy spawn roll ($84:D410: lda $0F20 / cmp #$03 / bcs $D470 -> 7 bytes)
assert read1($04D410) == $AD && read1($04D411) == $20 && read1($04D412) == $0F && read1($04D413) == $C9 && read1($04D414) == $03 && read1($04D415) == $B0 && read1($04D416) == $59, "convoy: unexpected bytes at $84:D410"
org $84D410
    jml cv_map_spawn_roll
    nop : nop : nop

;; 13. Overworld map convoy reached destination uncontested ($84:D4AE: 11 bytes)
assert read1($04D4AE) == $BD && read1($04D4AF) == $24 && read1($04D4B0) == $0F && read1($04D4B1) == $09 && read1($04D4B2) == $40 && read1($04D4B6) == $4C && read1($04D4B7) == $17 && read1($04D4B8) == $D4, "convoy: unexpected bytes at $84:D4AE"
org $84D4AE
    jml cv_map_missed
    nop : nop : nop : nop : nop : nop : nop

;; 14. Universal enemy template HP & damage load ($83:FA63: lda $B93D,x / sta $08 / lda $B941,y / sta $0A -> 10 bytes)
assert read1($03FA63) == $BD && read1($03FA64) == $3D && read1($03FA65) == $B9 && read1($03FA66) == $85 && read1($03FA67) == $08 && read1($03FA68) == $B9 && read1($03FA69) == $41 && read1($03FA6A) == $B9 && read1($03FA6B) == $85 && read1($03FA6C) == $0A, "convoy: unexpected bytes at $83:FA63"
org $83FA63
    jsl cv_enemy_scale
    nop : nop : nop : nop : nop : nop

;; 15. ENHANCED Hold-SELECT skip tail ($8B:FFBF: lda #$88 / sta $AB / rtl -> 5 bytes at end of cs_skip_body)
assert read1($0BFFBF) == $A9 && read1($0BFFC0) == $88 && read1($0BFFC1) == $85 && read1($0BFFC2) == $AB && read1($0BFFC3) == $6B, "convoy: unexpected bytes at $8B:FFBF"
org $8BFFBF
    jml cv_skip_finish
    nop

;; ================= Code & Data in Bank $A0 (Expanded 2 MB FastROM) =================
org $A08000

;; ---- Cold boot init ----
cv_cold:
    jsl !PREV_COLD
    php
    sep #$30
    lda.l !CV_SIG
    cmp #$C5
    bne .wipe
    lda.l !CV_VER
    cmp #$04
    beq .done
.wipe:
    lda #$C5
    sta.l !CV_SIG
    lda #$04
    sta.l !CV_VER
    lda #$00
    ldx #$02
.clr:
    cpx #$06                ; preserve !CV_FORCE/$47-$48 if pre-poked before boot
    beq .skip_f
    cpx #$07
    beq .skip_f
    cpx #$08
    beq .skip_f
    cpx #$48                ; preserve !CV_FVAR_EN ($7EF988) & !CV_FVAR ($7EF989)
    beq .skip_f
    cpx #$49
    beq .skip_f
    sta.l $7EF940,x
.skip_f:
    inx
    cpx #$C0
    bne .clr
    lda #$FF
    sta.l !CV_RANK
    lda #$A5
    sta.l !CV_ENT
    lda #$5A
    sta.l !CV_ENT+1
.done:
    plp
    rtl

;; ---- CONVOY option helpers ----
;; cv_opt_get: A = 0 SKIP / 1 STANDARD / 2 ENHANCED. Invalid signature or value -> ENHANCED. m8, preserves X/Y.
cv_opt_get:
    lda.l !CVOPT_SIG
    cmp #$D3
    bne .enh
    lda.l !CVOPT
    cmp #$03
    bcc .ok
.enh:
    lda #$02
.ok:
    rts

;; cv_do_skip: JSL. Runs the Hold-SELECT skip action (cs_skip_body, asm/cargoskip.asm) with D = 0, because
;; $80:81BD writes the new task through D. Used by the CONVOY = SKIP option.
cv_do_skip:
    assert read1($0BFF5B) == $C2 && read1($0BFF5C) == $10 && read1($0BFF5D) == $A2 && read1($0BFF5E) == $C0, "convoy: cs_skip_body is not at $8B:FF5B"
    phd
    php
    rep #$20
    lda #$0000
    tcd
    sep #$20
    jsl $8BFF5B             ; cs_skip_body (asm/cargoskip.asm), shared with the Hold-SELECT skip
    plp
    pld
    rtl

;; ---- BG1 Screen Map read hook ($83:F3F1 & $83:F48A) ----
;; Entry: M=8, X=8, Y = screen map index (0..63). Returns A = screen_id << 3.
cv_bgmap_read:
    lda.l $7E00AF
    cmp #$09
    bne .stock
    jsr cv_opt_get
    cmp #$02
    bne .stock              ; SKIP / STANDARD: stock screen map
    phx
    tyx
    lda.l !CV_BGMAP,x
    plx
    asl : asl : asl
    rtl
.stock:
    lda ($C6),y
    asl : asl : asl
    rtl

;; ---- 16-bit xorshift798 PRNG (period 65535; preserves X/Y, returns 16-bit A in M=16) ----
cv_rand16:
    rep #$20
    lda.l !CV_RNG
    bne .nz
    lda #$ACE1
.nz:
    sta.l !CV_TMP0
    asl #7
    eor.l !CV_TMP0
    sta.l !CV_TMP0
    lsr #9
    eor.l !CV_TMP0
    sta.l !CV_TMP0
    asl #8
    eor.l !CV_TMP0
    bne .ok
    lda #$ACE1
.ok:
    sta.l !CV_RNG
    rts

;; ---- Stage map-load complete ($80:E71B) ----
;; Displaced: sep #$30 / lda $AF / cmp #$0A
cv_stage_init:
    sep #$30
    lda $AF
    cmp #$09
    beq +
    jmp .exit
+
    jsr cv_opt_get
    cmp #$02
    beq +
    jmp .exit               ; SKIP / STANDARD: leave the stock stage load untouched
+

    phb : php
    phk : plb               ; DB = $A0

    ;; 1. Clear per-run trackers
    sep #$20
    lda #$00
    sta.l !CV_HITS
    sta.l !CV_SP
    sta.l !CV_BKILL
    sta.l !CV_BSPWN
    sta.l !CV_LEGIT
    sta.l !CV_PSEQ
    sta.l !CV_FRAME
    sta.l !CV_FRAME+1
    sta.l !CV_BSLOTS
    sta.l !CV_BSLOTS+1
    sta.l !CV_BSLOTS+2
    sta.l !CV_BSLOTS+3
    sta.l !CV_BTIME
    sta.l !CV_BTIME+1
    sta.l !CV_BHIT
    sta.l !CV_BHIT+1
    sta.l !CV_BSP
    sta.l !CV_BSP+1
    sta.l !CV_BJET
    sta.l !CV_BJET+1
    sta.l !CV_BTOT
    sta.l !CV_BTOT+1
    sta.l !CV_SP_WIN
    sta.l !CV_SP_TRK
    sta.l !CV_SP_MULTI
    sta.l !CV_SP_TARGS
    sta.l !CV_SP_SHK
    sta.l !CV_TRK_KILL
    sta.l !CV_TRK_ESC
    sta.l !CV_TRK_SEEN
    sta.l !CV_NIGHT_AP
    sta.l !CV_TRK_NXT
    sta.l !CV_BRANK
    sta.l !CV_BRANK+1
    lda #!CV_TRK_FIRE_CD
    sta.l !CV_TRK_FCD
    lda #!CV_ESC_FIRE_CD
    sta.l !CV_ESC_FCD
    lda #$FF
    sta.l !CV_RANK

    ;; 2. Compute or load seed
    lda.l !CV_FORCE
    cmp #$A5
    bne .live_seed
    rep #$20
    lda.l !CV_FSEED
    bne .seed_ok
    lda #$0001
    bra .seed_ok
.live_seed:
    rep #$20
    lda $001A
    eor.l !CV_ENT
    eor $00CC
    eor $00E0
    clc
    adc #$9E37
    bne .seed_ok
    lda #$ACE1
.seed_ok:
    sta.l !CV_SEED
    sta.l !CV_RNG
    eor #$B504
    sta.l !CV_ENT

    ;; 3. Choose variant (test override or campaign-weighted procgen)
    sep #$20
    lda.l !CV_FVAR_EN
    cmp #$A5
    bne .pick_var
    lda.l !CV_FVAR
    cmp #$05
    bcc .var_ok
    lda #$00
    bra .var_ok
.pick_var:
    jsr cv_rand16
    sep #$20
    and #$07                ; r = 0..7
    sta.l !CV_TMP0
    lda.l $7E00AE           ; campaign cleared-stage counter (BCD: $01 early .. $0A late)
    cmp #$04
    bcs .late_var
    ;; Early campaign ($AE < 4): 0..1 Canyon (25%), 2..4 Fleeing (37.5%), 5..6 Night (25%), 7 Escort (12.5%)
    lda.l !CV_TMP0
    cmp #$02
    bcc .v_canyon
    cmp #$05
    bcc .v_flee
    cmp #$07
    bcc .v_night
    bra .v_escort
.late_var:
    ;; Later campaign ($AE >= 4): 0 Fleeing (12.5%), 1..2 Night (25%), 3..5 Escort (37.5%), 6..7 Air (25%)
    lda.l !CV_TMP0
    beq .v_flee
    cmp #$03
    bcc .v_night
    cmp #$06
    bcc .v_escort
    lda #$04                ; Air Convoy
    bra .var_ok
.v_escort:
    lda #$03                ; Escorted Convoy
    bra .var_ok
.v_night:
    lda #$02
    bra .var_ok
.v_flee:
    lda #$01
    bra .var_ok
.v_canyon:
    lda #$00
.var_ok:
    sta.l !CV_VAR

    ;; 4. Generate 6-jet procgen bounty schedule
    jsr cv_gen_bounties

    ;; 5. Generate 2-3 pillar multi-screen gap sequence
    jsr cv_gen_pillars

    plp : plb
.exit:
    sep #$30
    lda $AF
    cmp #$0A
    rtl

;; ---- Generate 6-entry bounty schedule ----
cv_gen_bounties:
    rep #$20
    lda #$00DC              ; first bounty around frame 220 (~3.7s)
    sta.l !CV_TMP1
    sep #$10
    ldx #$00
.loop:
    jsr cv_rand16
    rep #$20
    and #$007F              ; +0..127 frames jitter
    clc
    adc.l !CV_TMP1
    sta.l !CV_BSCHED,x      ; frame_lo, frame_hi
    clc
    adc #$00FA              ; +250 frames (~4.2s) base spacing
    sta.l !CV_TMP1
    jsr cv_rand16
    sep #$20
    and #$3F                ; 0..63
    clc
    adc #$28                ; Y = 40..103 px
    sta.l !CV_BSCHED+2,x
    jsr cv_rand16
    sep #$20
    and #$01                ; side: 0=right, 1=left
    sta.l !CV_BSCHED+3,x
    inx : inx : inx : inx
    cpx #$18
    bne .loop
    rts

;; ---- Pillar Archetype Table (12 strictly passable entries, 8 bytes each) ----
;; Layout: topRow, gapTop (0=solid), gapH (0 or 6..7 -> 48..56px), colStart (8..10), width (4/6/8), maskLo, maskHi, pad
cv_pillar_tbl:
    db 20,  0, 0, 10, 4, $00, $18, 0   ;  0: Solid Low Narrow   (rows 20..25, 160px sky)
    db 18,  0, 0,  9, 6, $00, $3C, 0   ;  1: Solid Med Medium   (rows 18..25, 144px sky)
    db 15,  0, 0, 10, 4, $00, $18, 0   ;  2: Solid Tall Narrow  (rows 15..25, 120px sky)
    db 20,  0, 0,  8, 8, $00, $7E, 0   ;  3: Solid Low Wide     (rows 20..25, 160px sky)
    db 10, 13, 6, 10, 4, $00, $18, 0   ;  4: Arch High Narrow   (gap 13..18 = 48px)
    db 11, 16, 6, 10, 4, $00, $18, 0   ;  5: Arch Mid  Narrow   (gap 16..21 = 48px)
    db 12, 19, 6, 10, 4, $00, $18, 0   ;  6: Arch Low  Narrow   (gap 19..24 = 48px)
    db 10, 13, 7,  9, 6, $00, $3C, 0   ;  7: Arch High Medium   (gap 13..19 = 56px)
    db 11, 16, 7,  9, 6, $00, $3C, 0   ;  8: Arch Mid  Medium   (gap 16..22 = 56px)
    db 12, 18, 7,  9, 6, $00, $3C, 0   ;  9: Arch Low  Medium   (gap 18..24 = 56px)
    db 11, 15, 7,  8, 8, $00, $7E, 0   ; 10: Arch Mid  Wide     (gap 15..21 = 56px)
    db 10, 12, 7,  8, 8, $00, $7E, 0   ; 11: Arch High Wide     (gap 12..18 = 56px)

;; Slot X layouts with guaranteed minimum reaction distance (>= 2 screens = 512px)
cv_x2_tbl:
    db 4, 7, 0
    db 3, 7, 0
    db 4, 8, 0
    db 3, 8, 0

cv_x3_tbl:
    db 2, 4, 7
    db 2, 4, 8

;; ---- Generate 2-3 independent pillar screens (Screens 10..12) + collision ----
cv_gen_pillars:
    ;; A. Copy 64-byte stock EX BG1 screen map ($81:AB8A) to !CV_BGMAP, replacing stock $09 with $02
    sep #$30
    ldx #$00
.cp_map:
    lda.l $81AB8A,x
    cmp #$09
    bne .not9
    lda #$02
.not9:
    sta.l !CV_BGMAP,x
    inx
    cpx #$40
    bne .cp_map

    ;; B. Clear stock pillar collision masks at screen X=4 ($7E:B010) and X=7 ($7E:B01C) for rows 0..25
    rep #$30
    ldx #$0000
    lda #$0000
.clr_stock:
    sta.l $7EB010,x
    sta.l $7EB01C,x
    txa : clc : adc #$0080 : tax
    lda #$0000
    cpx #$0D00
    bne .clr_stock

    ;; C. Decide pillar count (2 or 3) and slot X positions
    sep #$10
    jsr cv_rand16
    sep #$20
    and #$01
    clc : adc #$02          ; 2 or 3
    sta.l !CV_PCOUNT

    cmp #$03
    beq .pick_x3
    jsr cv_rand16
    sep #$20
    and #$03                ; 0..3
    sta.l !CV_TMP0
    asl : clc : adc.l !CV_TMP0
    tax
    lda.w cv_x2_tbl,x     : sta.l !CV_PINFO+0
    lda.w cv_x2_tbl+1,x   : sta.l !CV_PINFO+8
    lda #$00              : sta.l !CV_PINFO+16
    bra .gen_styles
.pick_x3:
    jsr cv_rand16
    sep #$20
    and #$01                ; 0..1
    sta.l !CV_TMP0
    asl : clc : adc.l !CV_TMP0
    tax
    lda.w cv_x3_tbl,x     : sta.l !CV_PINFO+0
    lda.w cv_x3_tbl+1,x   : sta.l !CV_PINFO+8
    lda.w cv_x3_tbl+2,x   : sta.l !CV_PINFO+16

    ;; D. Pick archetype per slot with slalom variation (avoid identical consecutive archway gaps)
.gen_styles:
    lda #$00
    sta.l !CV_SLOT_I
    sta.l !CV_SLOT_OFF
    lda #$FF
    sta.l !CV_BASE_M+1      ; previous slot gapTop ($FF = none)
.style_loop:
    jsr cv_rand16
    sep #$20
    pha
    lda.l !CV_VAR
    cmp #$04                ; Air Convoy: low ground ridges only (style 0 or 3 -> 160px open sky)
    bne .not_air_st
    pla
    and #$01
    beq .st_ok
    lda #$03
    bra .st_ok
.not_air_st:
    pla
    and #$0F                ; 0..15 -> 0..11 (bias 12..15 -> archways 4..7)
    cmp #$0C
    bcc .st_ok
    sec : sbc #$08
.st_ok:
    sta.l !CV_TMP0          ; candidate styleIdx
    asl #3
    tay                     ; Y = styleIdx * 8
    lda.w cv_pillar_tbl+1,y ; gapTop
    beq .accept_st
    cmp.l !CV_BASE_M+1      ; same gapTop as previous slot?
    bne .accept_st
    lda.l !CV_TMP0
    inc a
    cmp #$0C
    bcc .st_ok2
    lda #$04
.st_ok2:
    sta.l !CV_TMP0
    asl #3
    tay
.accept_st:
    ;; X = slot * 8 (for long indexed STA.l !CV_PINFO,x), Y = styleIdx * 8 (for LDA.w cv_pillar_tbl,y)
    lda.l !CV_SLOT_OFF
    tax
    lda.l !CV_SLOT_I
    clc : adc #$0A          ; bgScreen = 10 + slot (10, 11, 12)
    sta.l !CV_PINFO+1,x
    lda.l !CV_TMP0
    sta.l !CV_PINFO+2,x
    lda.w cv_pillar_tbl+0,y : sta.l !CV_PINFO+3,x ; topRow
    lda.w cv_pillar_tbl+1,y : sta.l !CV_PINFO+4,x ; gapTop
    sta.l !CV_BASE_M+1
    lda.w cv_pillar_tbl+2,y : sta.l !CV_PINFO+5,x ; gapH
    lda.w cv_pillar_tbl+3,y : sta.l !CV_PINFO+6,x ; colStart
    lda.w cv_pillar_tbl+4,y : sta.l !CV_PINFO+7,x ; width

    jsr cv_build_one_pillar

    sep #$30
    lda.l !CV_SLOT_OFF
    clc : adc #$08
    sta.l !CV_SLOT_OFF
    lda.l !CV_SLOT_I
    inc a
    sta.l !CV_SLOT_I
    cmp.l !CV_PCOUNT
    bcs +
    jmp .style_loop
+

    ;; Mirror slot 0 into Phase 1 legacy fields (!CV_PSTYLE..PWID)
    sep #$20
    lda.l !CV_PINFO+2 : sta.l !CV_PSTYLE
    lda.l !CV_PINFO+3 : sta.l !CV_PTOP
    lda.l !CV_PINFO+4 : sta.l !CV_PGAP_T
    lda.l !CV_PINFO+5 : sta.l !CV_PGAP_H
    lda.l !CV_PINFO+7 : sta.l !CV_PWID
    rts

;; ---- Build one pillar slot (uses !CV_SLOT_I and !CV_SLOT_OFF) ----
cv_build_one_pillar:
    ;; 1. Copy 2048 bytes ($800) from Screen 02 ($7F:1000) -> Screen (10+slot) ($7F:5000 + slot*$800)
    sep #$30
    lda.l !CV_SLOT_I
    rep #$30
    and #$00FF
    xba                     ; * $0100
    asl #3                  ; * $0800
    clc : adc #$5000
    sta.l !CV_TMP2          ; dest base in bank $7F ($5000, $5800, or $6000)

    ;; Copy using MVN $7F, $7F (src X=$1000, dst Y=destBase, count A=$07FF) - fast & clean!
    phb
    ldx #$1000
    lda.l !CV_TMP2
    tay
    lda #$07FF
    mvn $7F, $7F
    plb

    ;; 2. Register bgScreen (10+slot) in !CV_BGMAP[32 + screenX]
    sep #$30
    lda.l !CV_SLOT_OFF
    tax
    lda.l !CV_PINFO+1,x     ; bgScreen (10..12)
    pha
    lda.l !CV_PINFO+0,x     ; screenX (3..8)
    clc : adc #$20          ; row 1 offset (32)
    tax
    pla
    sta.l !CV_BGMAP,x

    ;; 3. Collision base offset in bank $7E: $B000 + screenX * 4
    lda.l !CV_SLOT_OFF
    tax
    lda.l !CV_PINFO+0,x
    rep #$20
    and #$00FF
    asl #2                  ; screenX * 4
    clc : adc #$B000
    sta.l !CV_TMP1          ; collision base in $7E

    ;; 4. Fetch 16-bit collision mask into !CV_TMP0
    sep #$20
    lda.l !CV_PINFO+2,x     ; styleIdx
    asl #3
    tay
    rep #$20
    lda.w cv_pillar_tbl+5,y
    sta.l !CV_TMP0

    ;; 5. Stamp rows topRow..25 into BG1 screen ($7F:destBase) and collision ($7E:collBase)
    sep #$30
    lda.l !CV_PINFO+3,x     ; topRow
    sta.l !CV_TMP3          ; lo = curRow
    lda.l !CV_PINFO+4,x
    clc : adc.l !CV_PINFO+5,x
    sta.l !CV_TMP3+1        ; hi = gapBot

.row_loop:
    sep #$30
    lda.l !CV_SLOT_OFF
    tax
    lda.l !CV_TMP3          ; curRow
    cmp #26
    bcc +
    jmp .rows_done
+

    ;; Skip if inside open gap
    lda.l !CV_PINFO+5,x     ; gapH
    beq .solid_row
    lda.l !CV_TMP3
    cmp.l !CV_PINFO+4,x     ; curRow < gapTop?
    bcc .solid_row
    cmp.l !CV_TMP3+1        ; curRow >= gapBot?
    bcs .solid_row
    jmp .next_row

.solid_row:
    ;; Write collision mask at $7E:(collBase + curRow * $80) using X (long indexed!)
    lda.l !CV_TMP3
    rep #$30
    and #$00FF
    asl #7                  ; curRow * $80
    clc : adc.l !CV_TMP1
    tax
    lda.l !CV_TMP0
    sta.l $7E0000,x

    ;; Stamp BG1 rock tiles at $7F:(destBase + curRow * 64 + colStart * 2) for width tiles
    ;; Rock tile source: stock Screen 09 row 21 ($7F:4D54 left, $7F:4D56/$7F:4D58 body, $7F:4D5E right)
    sep #$30
    lda.l !CV_SLOT_OFF
    tax
    lda.l !CV_PINFO+6,x     ; colStart (8..10)
    asl a                   ; colStart * 2 (16..20)
    pha                     ; stack: colStart*2 (1 byte)
    lda.l !CV_PINFO+7,x     ; width (4, 6, or 8)
    pha                     ; stack: width (1 byte), colStart*2 (1 byte)

    lda.l !CV_TMP3          ; curRow
    rep #$30
    and #$00FF
    asl #6                  ; curRow * 64
    clc : adc.l !CV_TMP2    ; + destBase
    tay                     ; Y = row start in $7F

    sep #$20
    pla                     ; width (4, 6, or 8)
    pha                     ; keep width on stack? No, transfer to Y after computing X!
    ;; Stack right now: [width (1B), colStart*2 (1B)]
    ;; Pop width -> !CV_BASE_M (temp byte), pop colStart*2 -> add to Y -> X!
    pla                     ; width
    sta.l !CV_BASE_M
    pla                     ; colStart * 2
    rep #$20
    and #$00FF
    pha
    tya
    clc : adc 1,s
    tax                     ; X = exact dest offset in bank $7F!
    pla                     ; clean stack

    lda.l !CV_BASE_M
    and #$00FF
    tay                     ; Y = remaining tile count (4, 6, or 8)

    ;; Left edge tile
    lda.l $7F4D54
    sta.l $7F0000,x
    inx : inx
    dey
.mid_t:
    cpy #$0001
    beq .right_t
    tya
    bit #$0001
    beq .body_a
    lda.l $7F4D56
    bra .put_t
.body_a:
    lda.l $7F4D58
.put_t:
    sta.l $7F0000,x
    inx : inx
    dey
    bra .mid_t
.right_t:
    lda.l $7F4D5E
    sta.l $7F0000,x

.next_row:
    sep #$30
    lda.l !CV_TMP3
    inc a
    sta.l !CV_TMP3
    jmp .row_loop
.rows_done:
    rts

;; ---- Player hit hook ($84:E1D5) ----
cv_hit:
    jsl !PREV_HIT
    php
    sep #$20
    lda.l $7E00AF
    cmp #$09
    bne .done
    jsr cv_opt_get
    cmp #$02
    bne .done
    lda.l !CV_HITS
    cmp #$FF
    beq .extra_dmg
    inc a
    sta.l !CV_HITS
.extra_dmg:
    ;; ENHANCED lethality: extra HP damage per hit (clamped to min 1 -> enters DANGER in 2-3 hits)
    lda.l $7E1008
    sec
    sbc #!CV_EX_EXTRA_DMG
    beq .min1
    bpl .st_hp
.min1:
    lda #$01
.st_hp:
    sta.l $7E1008
.done:
    plp
    rtl

;; ---- Special weapon fire hook ($84:E7BC) ----
cv_special:
if !HAS_RUMBLE_SP
    jsl !PREV_SP
else
    ldx $00F5
    dec $00DD,x
endif
    php
    sep #$20
    lda.l $7E00AF
    cmp #$09
    bne .done
    jsr cv_opt_get
    cmp #$02
    bne .done
    lda.l !CV_SP
    cmp #$FF
    beq .win
    inc a
    sta.l !CV_SP
.win:
    lda #90                 ; 90-frame (1.5s) special-mastery tracking window
    sta.l !CV_SP_WIN
    lda #$00
    sta.l !CV_SP_SHK
.done:
    plp
    rtl


;; ---- EX per-frame tick ($84:C652): Night Raid, Fleeing Convoy, bounty scheduler + gold palette ----
cv_ex_tick:
    jsr cv_opt_get
    cmp #$02
    beq .enhanced
    cmp #$00
    bne .stock_tick
    ;; SKIP: end the mission at once through the Hold-SELECT skip action (base $20,000 + 5,000 pts, no rank)
    lda.l $7E00A7           ; never in attract / demo
    bne .stock_tick
    lda.l $7E00AB
    ora.l $7E00AA
    bne .stock_tick
    jsl cv_do_skip
.stock_tick:                ; displaced: rep #$20 / sec / sed / lda $31 (flags and M as the stock code leaves them)
    rep #$20
    sec
    sed
    lda $31
    rtl
.enhanced:
    php : phb : phx : phy
    phk : plb               ; DB = $A0

    rep #$20
    lda.l !CV_FRAME
    inc a
    sta.l !CV_FRAME

    ;; Decrement special-mastery active window if > 0
    sep #$20
    lda.l !CV_SP_WIN
    beq .sp_zero
    dec a
    sta.l !CV_SP_WIN
.sp_zero:

    ;; Night Raid: apply darkened midnight CGRAM transform once after stage init
    lda.l !CV_VAR
    cmp #$02
    bne .not_night
    lda.l !CV_NIGHT_AP
    bne .not_night
    rep #$20
    lda.l !CV_FRAME
    cmp #$0002
    bcc .not_night
    jsr cv_apply_night_pal
.not_night:

    ;; Pre-mission Saki radio callout (draw at frame 6, clear at frame 165)
    jsr cv_saki_callout

    ;; Fleeing Convoy: accelerate trucks rightward and check offscreen escape
    sep #$20
    lda.l !CV_VAR
    cmp #$01
    bne .not_flee
    jsr cv_flee_tick
.not_flee:

    ;; Escorted Convoy (variant 3): spawn & patrol mini-boss gunship
    sep #$20
    lda.l !CV_VAR
    cmp #$03
    bne .not_esc
    jsr cv_escort_tick
.not_esc:

    ;; Air Convoy (variant 4): airborne transport formation replacing ground trucks
    sep #$20
    lda.l !CV_VAR
    cmp #$04
    bne .not_air
    jsr cv_air_tick
.not_air:

    ;; ENHANCED lethality: faster turrets + live cargo truck aimed anti-air shots
    jsr cv_lethality_tick

    ;; Maintain 2 tracked bounty jet slots: free dead ones & apply gold palette ($2E = pal 7)
    sep #$30
    lda #$00
    sta.l !CV_TMP2          ; active bounty count
    sta.l !CV_TMP3          ; loop index (0, 2)
.chk_loop:
    sep #$30
    lda.l !CV_TMP3
    tax
    rep #$30
    lda.l !CV_BSLOTS,x
    beq .chk_next
    tax                     ; X = enemy slot addr ($1740..$1A80)
    sep #$20
    lda.l $7E0000,x
    bpl .slot_dead
    lda.l $7E0001,x
    cmp #$88
    bne .still_alive
    lda.l $7E0002,x
    cmp #$FC
    beq .slot_dead
.still_alive:
    lda.l !CV_TMP2
    inc a
    sta.l !CV_TMP2
    lda.l $7E0001,x
    cmp #$F7
    bne .tint
    lda.l $7E0002,x
    cmp #$CC
    beq .chk_next
.tint:
    lda #$2E                ; gold/yellow sprite palette row
    sta.l $7E0027,x
    bra .chk_next
.slot_dead:
    sep #$30
    lda.l !CV_TMP3
    tax
    rep #$20
    lda #$0000
    sta.l !CV_BSLOTS,x
.chk_next:
    sep #$30
    lda.l !CV_TMP3
    inc a : inc a
    sta.l !CV_TMP3
    cmp #$04
    bne .chk_loop

    ;; Check if next scheduled bounty jet is due
    sep #$30
    lda.l !CV_PSEQ
    cmp #6
    bcc .has_more
    jmp .tick_done
.has_more:
    asl #2
    tax
    rep #$20
    lda.l !CV_BSCHED,x
    cmp.l !CV_FRAME
    beq .do_spawn
    bcc .do_spawn
    jmp .tick_done
.do_spawn:
    sep #$20
    lda.l !CV_PSEQ
    inc a
    sta.l !CV_PSEQ
    lda.l !CV_VAR
    cmp #$03
    bne .cap2
    lda.l !CV_ESC_KILL
    bne .cap2
    lda.l !CV_TMP2
    cmp #1                  ; cap 1 live bounty jet while escort gunship is alive
    bcc .cap_ok
    jmp .tick_done
.cap2:
    lda.l !CV_TMP2
    cmp #2
    bcc .cap_ok
    jmp .tick_done          ; cap 2 live bounty jets
.cap_ok:
    lda.l !CV_BSCHED+2,x
    sta.l !CV_TMP0          ; y_px
    lda.l !CV_BSCHED+3,x
    sta.l !CV_TMP1          ; side
    rep #$30
    ldx #$1780
.find_slot:
    sep #$20
    lda.l $7E0000,x
    beq .got_slot
    rep #$20
    txa
    clc
    adc #$0040
    tax
    cmp #$1AC0
    bcc .find_slot
    jmp .tick_done

.got_slot:
    rep #$30
    lda #$0000
    ldy #$0020
.zslot:
    sta.l $7E0000,x
    inx : inx
    dey
    bne .zslot
    txa
    sec
    sbc #$0040
    tax
    sep #$20
    lda #$80
    sta.l $7E0000,x
    lda #$F7
    sta.l $7E0001,x
    lda #$CC
    sta.l $7E0002,x
    lda #$02
    sta.l $7E0003,x
    lda.l !CV_TMP0
    sta.l $7E0014,x
    lda #$00
    sta.l $7E0015,x
    lda.l !CV_TMP1
    sta.l $7E0030,x
    rep #$20
    lda.l !CV_BSLOTS
    bne .rec2
    txa
    sta.l !CV_BSLOTS
    bra .inc_spwn
.rec2:
    txa
    sta.l !CV_BSLOTS+2
.inc_spwn:
    sep #$20
    lda.l !CV_BSPWN
    inc a
    sta.l !CV_BSPWN

.tick_done:
    sep #$30
    ply : plx : plb : plp
    rep #$20
    sec
    sed
    lda $31
    rtl

;; ---- Night Raid CGRAM Palette Transform ----
cv_apply_night_pal:
    rep #$30
    lda #$2842              ; midnight navy backdrop (B=10, G=2, R=2)
    sta.l $7E0700

    ldx #$0040              ; start at color 32 ($7E:0740)
.pal_loop:
    lda.l $7E0700,x
    beq .pal_next
    sta.l !CV_TMP0
    and #$001F
    lsr #2
    sta.l !CV_TMP1          ; R'
    lda.l !CV_TMP0
    and #$03E0
    lsr #2
    and #$03E0
    ora.l !CV_TMP1
    sta.l !CV_TMP1          ; R' | G'
    lda.l !CV_TMP0
    and #$7C00
    lsr #1
    and #$7C00
    clc : adc #$1000        ; +4 blue bias (cool moonlit tint)
    cmp #$7C00
    bcc .b_ok
    lda #$7C00
.b_ok:
    ora.l !CV_TMP1
    sta.l $7E0700,x
.pal_next:
    inx : inx
    cpx #$0100              ; stop at $7E:0800 (sprite palettes untouched!)
    bne .pal_loop

    sep #$20
    lda #$01
    sta.l $7E006C           ; flag NMI CGRAM DMA
    sta.l !CV_NIGHT_AP
    rts

;; ---- Fleeing Convoy Per-Frame Update ----
cv_flee_tick:
    rep #$20
    lda.l !CV_FRAME
    cmp #120                ; 2s grace before accelerating
    bcs +
    jmp .f_done
+
    cmp #960
    bcs .do_step
    cmp #540
    bcs .every2
    and #$0003
    bne .check_seen_only
    bra .do_step
.every2:
    and #$0001
    bne .check_seen_only
.do_step:
    sep #$20
    lda #$01
    sta.l !CV_TMP2
    bra .loop_trucks
.check_seen_only:
    sep #$20
    lda #$00
    sta.l !CV_TMP2

.loop_trucks:
    sep #$20
    lda #$00
    sta.l !CV_TMP3          ; i = 0..2
    lda #$01
    sta.l !CV_TMP3+1        ; bitmask = 1 << i
    rep #$10
    ldx #$1500
.trk_loop:
    sep #$20
    lda.l $7E0000,x
    bmi +
    jmp .trk_next
+
    lda.l $7E0001,x
    cmp #$64
    beq +
    jmp .trk_next
+
    rep #$20
    lda.l $7E0011,x
    bpl +
    jmp .trk_step
+
    cmp #$00F8
    bcs .chk_esc
    sep #$20
    lda.l !CV_TRK_SEEN
    ora.l !CV_TMP3+1
    sta.l !CV_TRK_SEEN
    rep #$20
.chk_esc:
    sep #$20
    lda.l !CV_TRK_SEEN
    and.l !CV_TMP3+1
    beq .trk_step
    rep #$20
    lda.l $7E0011,x
    cmp #$0118
    bcc .trk_step

    ;; TRUCK ESCAPED!
    sep #$20
    lda #$00
    sta.l $7E0000,x
    lda.l !CV_TRK_ESC
    inc a
    sta.l !CV_TRK_ESC
    lda.l $7E14F0
    beq .trk_next
    dec a
    sta.l $7E14F0
    bne .trk_next

    ;; All 3 trucks resolved (killed + escaped == 3)!
    lda #$00
    sta.l $7E14C0           ; kill EX timer controller
    lda.l !CV_TRK_KILL
    bne .partial_clear
    ;; 0 trucks killed -> NO BONUS (timeout equivalent) + Enemy Resupplied
    lda #$01
    sta.l !CV_RESUP
    lda.l !CV_RESUP_C
    cmp #$FF
    beq +
    inc a
    sta.l !CV_RESUP_C
+   lda #$88
    sta.l $7E00B2
    sta.l $7E00AB
    bra .trigger_end
.partial_clear:
    lda #$01
    sta.l !CV_LEGIT
    lda #$88
    sta.l $7E00AB
.trigger_end:
    phx : php
    phd
    rep #$20
    lda #$0000
    tcd
    sep #$20
    rep #$10
    lda #$CF
    xba
    lda #$AE
    ldx #$0000
    jsl $8081BD
    pld
    plp : plx
    bra .f_done

.trk_step:
    sep #$20
    lda.l !CV_TMP2
    beq .trk_next
    rep #$20
    lda.l $7E0011,x
    inc a
    sta.l $7E0011,x

.trk_next:
    rep #$20
    txa : clc : adc #$0040 : tax
    sep #$20
    lda.l !CV_TMP3+1
    asl a
    sta.l !CV_TMP3+1
    lda.l !CV_TMP3
    inc a
    sta.l !CV_TMP3
    cmp #$03
    bcs +
    jmp .trk_loop
+
.f_done:
    rts

;; ---- Money reward queue hook ($83:FE30): bounty kills + special-mastery target/multi-kills ----
cv_money_q:
    php                     ; stock instruction at $83:FE30 (saved for $83:FE40 PLP!)
    sep #$20
    pha                     ; save 8-bit money table index
    lda.l $7E00AF
    cmp #$09
    bne .mq_orig
    jsr cv_opt_get
    cmp #$02
    bne .mq_orig
    lda.l $7E00AB
    bne .mq_orig

    ;; 1. Special-mastery target / multi-kill tracking if special window is active
    lda.l !CV_SP_WIN
    beq .mq_bounty
    lda.l !CV_SP_TARGS
    cmp #$FF
    beq .mq_mk
    inc a
    sta.l !CV_SP_TARGS
.mq_mk:
    lda.l !CV_SP_SHK
    inc a
    sta.l !CV_SP_SHK
    cmp #$02
    bne .mq_bounty
    lda.l !CV_SP_MULTI
    cmp #$FF
    beq .mq_bounty
    inc a
    sta.l !CV_SP_MULTI

    ;; 2. Check if X (enemy slot addr) matches either tracked bounty slot
.mq_bounty:
    rep #$30
    txa
    cmp.l !CV_BSLOTS
    beq .is_b0
    cmp.l !CV_BSLOTS+2
    beq .is_b1
    bra .mq_orig
.is_b0:
    lda #$0000 : sta.l !CV_BSLOTS
    bra .inc_bk
.is_b1:
    lda #$0000 : sta.l !CV_BSLOTS+2
.inc_bk:
    sep #$20
    lda.l !CV_BKILL
    cmp #$FF
    beq .mq_orig
    inc a
    sta.l !CV_BKILL
.mq_orig:
    sep #$30
    pla
    ldx $00C4
    jml $83FE36

;; ---- Results screen hook ($80:D09E) ----
cv_results:
    php : phb
    phk : plb
    sep #$30
    lda $AF
    cmp #$09
    beq +
    jmp .ret
+
    jsr cv_opt_get
    cmp #$02
    beq +
    jmp .ret                ; SKIP / STANDARD: stock results, stock pay, no rank
+
    lda $B2
    beq +
    jmp .ret
+
    lda.l !CV_LEGIT
    bne +
    jmp .ret
+

    ;; ---- 0. Prorate base pay for Fleeing Convoy partial kills ----
    rep #$20
    lda #$0200
    sta.l !CV_BASE_M
    sep #$20
    lda.l !CV_VAR
    cmp #$01
    bne .calc_bonuses
    lda.l !CV_TRK_KILL
    cmp #$03
    bcs .calc_bonuses
    cmp #$02
    beq .base_2
    ;; 1 truck killed: $6,000 ($0060) + 2,000 pts ($0020)
    rep #$20
    lda #$0060 : sta $0F06 : sta.l !CV_BASE_M
    lda #$0020 : sta $0F04
    bra .calc_bonuses
.base_2:
    ;; 2 trucks killed: $12,000 ($0120) + 3,000 pts ($0030)
    rep #$20
    lda #$0120 : sta $0F06 : sta.l !CV_BASE_M
    lda #$0030 : sta $0F04

.calc_bonuses:
    ;; ---- 1. Time bonus (tuned for 35.00s clock) ----
    sep #$20
    lda #$00
    sta.l !CV_TMP0
    lda.l $7E14F3
    cmp #!CV_T4_SEC
    bcs .t4
    cmp #!CV_T3_SEC
    bcs .t3
    cmp #!CV_T2_SEC
    bcs .t2
    cmp #!CV_T1_SEC
    bcs .t1
    rep #$20 : lda #$0000 : sta.l !CV_BTIME : bra .do_hit
.t4:
    lda #$04 : sta.l !CV_TMP0
    rep #$20 : lda #!CV_T4_PAY : sta.l !CV_BTIME : bra .do_hit
.t3:
    lda #$03 : sta.l !CV_TMP0
    rep #$20 : lda #!CV_T3_PAY : sta.l !CV_BTIME : bra .do_hit
.t2:
    lda #$02 : sta.l !CV_TMP0
    rep #$20 : lda #!CV_T2_PAY : sta.l !CV_BTIME : bra .do_hit
.t1:
    lda #$01 : sta.l !CV_TMP0
    rep #$20 : lda #!CV_T1_PAY : sta.l !CV_BTIME

    ;; ---- 2. No-hit bonus ----
.do_hit:
    sep #$20
    lda.l !CV_HITS
    beq .h0
    cmp #$01
    beq .h1
    rep #$20 : lda #$0000 : sta.l !CV_BHIT : bra .do_sp
.h0:
    lda.l !CV_TMP0 : clc : adc #$03 : sta.l !CV_TMP0
    rep #$20 : lda #$0040 : sta.l !CV_BHIT : bra .do_sp
.h1:
    lda.l !CV_TMP0 : clc : adc #$01 : sta.l !CV_TMP0
    rep #$20 : lda #$0010 : sta.l !CV_BHIT

    ;; ---- 3. Special-Mastery bonus (NO penalty for using specials!) ----
.do_sp:
    sep #$20
    lda.l !CV_SP_TRK
    clc : adc.l !CV_SP_MULTI
    sta.l !CV_TMP1
    lda.l !CV_SP_TARGS
    cmp #$02
    bcc .sp_cap
    lda.l !CV_TMP1
    inc a
    sta.l !CV_TMP1
.sp_cap:
    lda.l !CV_TMP1
    cmp #$04
    bcc .sp_ok
    lda #$03
.sp_ok:
    sta.l !CV_TMP1
    clc : adc.l !CV_TMP0
    sta.l !CV_TMP0
    lda.l !CV_TMP1
    asl #4
    rep #$20
    and #$00FF
    sta.l !CV_BSP

    ;; ---- 4. Bounty-kill bonus ----
    sep #$20
    lda.l !CV_BKILL
    cmp #$06
    bcc .bk_ok
    lda #$05
.bk_ok:
    sta.l !CV_TMP1
    cmp #$04
    bcc .bk_pts
    lda #$03
.bk_pts:
    clc : adc.l !CV_TMP0
    sta.l !CV_TMP0
    lda.l !CV_TMP1
    asl #4
    rep #$20
    and #$00FF
    sta.l !CV_BJET

    ;; ---- 4b. Escort gunship kill bonus (+$3000 = $0030 BCD, +2 rank pts) ----
    sep #$20
    lda.l !CV_ESC_KILL
    beq .no_esc_b
    lda.l !CV_TMP0
    clc : adc #$02
    sta.l !CV_TMP0
    rep #$20
    lda #$0030
    sta.l !CV_BESC
    bra .do_sum
.no_esc_b:
    rep #$20
    lda #$0000
    sta.l !CV_BESC
.do_sum:
    ;; ---- 5. Compute Rank FIRST (S=0 >=9, A=1 >=7, B=2 >=5, C=3 >=3, D=4 <3) ----
    sep #$20
    lda.l !CV_TMP0
    cmp #9
    bcs .rk_s
    cmp #7
    bcs .rk_a
    cmp #5
    bcs .rk_b
    cmp #3
    bcs .rk_c
    lda #$04 : bra .rk_cap
.rk_s: lda #$00 : bra .rk_cap
.rk_a: lda #$01 : bra .rk_cap
.rk_b: lda #$02 : bra .rk_cap
.rk_c: lda #$03

.rk_cap:
    ;; Enforce Fleeing Convoy partial-kill rank caps: 2 trucks -> max C (3), 1 truck -> max D (4)
    sta.l !CV_RANK
    lda.l !CV_VAR
    cmp #$01
    bne .rk_pay
    lda.l !CV_TRK_KILL
    cmp #$03
    bcs .rk_pay
    cmp #$02
    beq .cap_c
    lda #$04
    sta.l !CV_RANK
    bra .rk_pay
.cap_c:
    lda.l !CV_RANK
    cmp #$03
    bcs .rk_pay
    lda #$03
    sta.l !CV_RANK

.rk_pay:
    ;; Look up rank-tier payout bonus (!CV_BRANK)
    sep #$30
    lda.l !CV_RANK
    asl a
    tax
    rep #$20
    lda.w cv_brank_tbl,x
    sta.l !CV_BRANK

    ;; ---- 6. Sum BCD bonus (including !CV_BRANK) -> !CV_BTOT, add to $0F06 and $0F04 ----
    sed
    clc
    lda.l !CV_BTIME
    adc.l !CV_BHIT
    adc.l !CV_BSP
    adc.l !CV_BJET
    adc.l !CV_BESC
    adc.l !CV_BRANK
    sta.l !CV_BTOT
    clc
    adc $0F06
    sta $0F06
    lda.l !CV_BTOT
    beq .no_pts
    clc
    lda $0F04
    adc #$0040
    sta $0F04
.no_pts:
    cld

.draw:
    jsr cv_draw_rank

.ret:
    plb : plp
    sep #$20
    ldy #$08
    rtl

;; ---- Draw "CONVOY RANK <S-D>" + "BONUS $XX000" on results screen ----
cv_txt_rank:
    db "CONVOY RANK "
cv_txt_bonus:
    db "BONUS $"
cv_rank_chr:
    db "SABCD"
cv_rank_atr:
    db $24, $28, $28, $20, $20

cv_draw_rank:
    sep #$30
    phb
    phk : plb
    ldx $6E
    cpx #$D0
    bcc .ok
    plb
    rts
.ok:
    ;; Packet 1: "CONVOY RANK X" (13 chars = 26 bytes) at VRAM $5A29 (row 17, col 9)
    lda #$80 : sta $0400,x : inx
    lda #$A9 : sta $0400,x : inx
    lda #$4E : sta $0400,x : inx
    lda #26  : sta $0400,x : inx
    ldy #$00
.l1:
    lda.w cv_txt_rank,y
    sta $0400,x : inx
    lda #$20
    sta $0400,x : inx
    iny
    cpy #12
    bne .l1
    lda.l !CV_RANK
    tay
    lda.w cv_rank_chr,y
    sta $0400,x : inx
    lda.w cv_rank_atr,y
    sta $0400,x : inx

    ;; Packet 2: "BONUS $XX000" (12 chars = 24 bytes) at VRAM $5A6A (row 19, col 10)
    lda #$80 : sta $0400,x : inx
    lda #$E9 : sta $0400,x : inx
    lda #$4E : sta $0400,x : inx
    lda #24  : sta $0400,x : inx
    ldy #$00
.l2:
    lda.w cv_txt_bonus,y
    sta $0400,x : inx
    lda #$28
    sta $0400,x : inx
    iny
    cpy #7
    bne .l2
    lda.l !CV_BTOT+1
    and #$0F
    clc : adc #$30
    sta $0400,x : inx
    lda #$28 : sta $0400,x : inx
    lda.l !CV_BTOT
    lsr #4
    clc : adc #$30
    sta $0400,x : inx
    lda #$28 : sta $0400,x : inx
    lda #$30 : sta $0400,x : inx : lda #$28 : sta $0400,x : inx
    lda #$30 : sta $0400,x : inx : lda #$28 : sta $0400,x : inx
    lda #$30 : sta $0400,x : inx : lda #$28 : sta $0400,x : inx
    stx $6E
    plb
    rts

;; ---- Legit cargo-kill decrement ($84:C793) ----
cv_cargo_dec:
    sep #$20
    jsr cv_opt_get
    cmp #$02
    beq .enh
    dec $14F0               ; SKIP / STANDARD: the stock decrement only
    rtl
.enh:
    pha
    lda.l !CV_TRK_KILL
    inc a
    sta.l !CV_TRK_KILL
    lda.l !CV_SP_WIN
    beq .no_sp
    lda.l !CV_SP_TRK
    inc a
    sta.l !CV_SP_TRK
    lda.l !CV_SP_TARGS
    cmp #$FF
    beq .sp_mk
    inc a
    sta.l !CV_SP_TARGS
.sp_mk:
    lda.l !CV_SP_SHK
    inc a
    sta.l !CV_SP_SHK
    cmp #$02
    bne .no_sp
    lda.l !CV_SP_MULTI
    cmp #$FF
    beq .no_sp
    inc a
    sta.l !CV_SP_MULTI
.no_sp:
    pla
    dec $14F0
    bne .not_zero
    pha
    lda #$01
    sta.l !CV_LEGIT
    pla
    lda #$00
.not_zero:
    rtl



;; ================= Phase 3: Saki Pre-Mission Callout, Escorted Convoy & Air Convoy =================

;; 16-entry signed sine table (amplitude +-16 px)
cv_sin16:
    db   0,   6,  11,  15,  16,  15,  11,   6
    db   0,  -6, -11, -15, -16, -15, -11,  -6

;; 28-char Saki pre-mission radio callouts (5 variants, 28 bytes each = 140 bytes)
cv_saki_lines:
    db "Supply trucks. Burn them.   "  ; 0: Canyon Run
    db "They will run. Cut them off "  ; 1: Fleeing Convoy
    db "Night op. Fly by instinct.  "  ; 2: Night Raid
    db "Gunship escort. Kill it.    "  ; 3: Escorted Convoy
    db "Air convoy. Intercept.      "  ; 4: Air Convoy

cv_saki_offs:
    db 0, 28, 56, 84, 112

;; ---- Pre-mission Saki one-line radio callout on BG3 ($4E42 = row 18, col 2) ----
;; Drawn at frame 80 (well after stage fade-in/READY) and cleared at frame 240 (~2.7s display).
cv_saki_callout:
    sep #$30
    lda.l !CV_SAKI_ST
    cmp #$02
    bcc +
    rts
+
    cmp #$01
    beq .sk_chk_clr
    rep #$20
    lda.l !CV_FRAME
    cmp #$0050
    bcs +
    sep #$30
    rts
+
    sep #$30
    lda.l $7E006E
    cmp #$B0
    bcc +
    rts
+
    tax
    lda #$80 : sta.l $7E0400,x : inx
    lda #$42 : sta.l $7E0400,x : inx   ; VRAM $4E42 (row 18, col 2)
    lda #$4E : sta.l $7E0400,x : inx
    lda #56  : sta.l $7E0400,x : inx
    lda.l !CV_VAR
    cmp #$05
    bcc .sk_vok
    lda #$00
.sk_vok:
    tay
    lda.w cv_saki_offs,y
    tay
    lda #28
    sta.l !CV_TMP0
.sk_lp:
    lda.w cv_saki_lines,y
    sta.l $7E0400,x : inx
    lda #$24 : sta.l $7E0400,x : inx
    iny
    lda.l !CV_TMP0
    dec a
    sta.l !CV_TMP0
    bne .sk_lp
    txa
    sta.l $7E006E
    lda #$01
    sta.l !CV_SAKI_ST
    rts
.sk_chk_clr:
    rep #$20
    lda.l !CV_FRAME
    cmp #$00F0
    bcs +
    sep #$30
    rts
+
    sep #$30
    lda.l $7E006E
    cmp #$B0
    bcc +
    rts
+
    tax
    lda #$80 : sta.l $7E0400,x : inx
    lda #$42 : sta.l $7E0400,x : inx
    lda #$4E : sta.l $7E0400,x : inx
    lda #56  : sta.l $7E0400,x : inx
    ldy #28
.sk_cl:
    lda #$20 : sta.l $7E0400,x : inx
    lda #$20 : sta.l $7E0400,x : inx
    dey
    bne .sk_cl
    txa
    sta.l $7E006E
    lda #$02
    sta.l !CV_SAKI_ST
    rts

;; ---- Escorted Convoy (variant 3): mini-boss gunship in enemy slot $1740 ----
;; State machine in !CV_ESC_INIT: 0=pending, 1=spawned via $82:CCF7, 2=hijacked & patrolling
cv_escort_tick:
    sep #$30
    lda.l !CV_ESC_KILL
    beq +
    rts
+
    lda.l !CV_ESC_INIT
    cmp #$02
    bne +
    jmp .esc_patrol
+
    cmp #$01
    beq .esc_hijack

    ;; State 0: spawn at frame 24 using stock $82:CCF7 (guaranteed crisp EX aircraft sprite!)
    rep #$20
    lda.l !CV_FRAME
    cmp #$0018
    bcs +
    sep #$30
    rts
+
    rep #$30
    ldx #$1740
    lda #$0000
    ldy #$0020
.ez:
    sta.l $7E0000,x
    inx : inx
    dey
    bne .ez
    sep #$20
    lda #$80 : sta.l $7E1740
    lda #$F7 : sta.l $7E1741
    lda #$CC : sta.l $7E1742
    lda #$02 : sta.l $7E1743
    lda #64  : sta.l $7E1754
    lda #$00 : sta.l $7E1755
    lda #$00 : sta.l $7E1770
    lda #$01 : sta.l !CV_ESC_INIT
    sep #$30
    rts

    ;; State 1: wait for $82:CCF7 init to complete, then convert to 16-HP mini-boss!
    ;; Keep stock $82:CCF7 hit handler (+$04..$06) & hitbox intact (guaranteed multi-HP + SFX + explosion)!
.esc_hijack:
    sep #$20
    lda.l $7E1741
    cmp #$F7
    bne +
    rts
+
    lda #$C8 : sta.l $7E1740        ; active + player-shot collidable
    lda #$64 : sta.l $7E1741        ; $84:C764 on-screen draw handler
    lda #$C7 : sta.l $7E1742
    lda #$04 : sta.l $7E1743
    lda #16  : sta.l $7E1748        ; 16 HP mini-boss gunship (fair within 43s on Gamer)
    lda #$2A : sta.l $7E1767        ; steel/crimson boss palette
    lda #$02 : sta.l !CV_ESC_INIT

.esc_patrol:
    sep #$20
    lda.l $7E1740
    bpl .esc_killed
    lda.l $7E1741
    cmp #$64
    bne .esc_killed

    ;; Upper-lane figure-8 patrol: X = 184 + sin(frame>>3), Y = 64 + sin(frame>>2)
    ;; Keep the gunship above the starting (Y=112) and truck firing lanes.
    rep #$20
    lda.l !CV_FRAME
    lsr #3
    and #$000F
    sep #$30
    tax
    lda.w cv_sin16,x
    rep #$20
    and #$00FF
    bit #$0080
    beq .xp
    ora #$FF00
.xp:
    clc : adc #$00B8
    sta.l $7E1751

    lda.l !CV_FRAME
    lsr #2
    and #$000F
    sep #$30
    tax
    lda.w cv_sin16,x
    rep #$20
    and #$00FF
    bit #$0080
    beq .yp
    ora #$FF00
.yp:
    clc : adc #$0040
    sta.l $7E1754
    sep #$30
    ;; Escort gunship aimed shot timer
    lda.l !CV_ESC_FCD
    beq .esc_fire
    dec a
    sta.l !CV_ESC_FCD
    rts
.esc_fire:
    lda #!CV_ESC_FIRE_CD
    sta.l !CV_ESC_FCD
    rep #$20
    lda.l $7E1751
    sta.l !CV_TMP0
    lda.l $7E1754
    sta.l !CV_TMP1
    sep #$30
    jsr cv_spawn_aimed_bullet
    rts

.esc_killed:
    sep #$30
    lda #$01
    sta.l !CV_ESC_KILL
    lda.l !CV_SP_WIN
    beq .esc_done
    lda.l !CV_SP_TARGS
    cmp #$FF
    beq .esc_mk
    inc a
    sta.l !CV_SP_TARGS
.esc_mk:
    lda.l !CV_SP_SHK
    inc a
    sta.l !CV_SP_SHK
    cmp #$02
    bne .esc_done
    lda.l !CV_SP_MULTI
    cmp #$FF
    beq .esc_done
    inc a
    sta.l !CV_SP_MULTI
.esc_done:
    rts

;; ---- Air Convoy (variant 4): 3 airborne transports in $1500/$1540/$1580 via stock $82:CCF7 ----
;; State machine in !CV_AIR_INIT: 0=pending, 1=spawned via $82:CCF7, 2=hijacked & flying formation
cv_air_bx: dw 148, 184, 220
cv_air_by: dw  60,  94, 128

cv_air_tick:
    sep #$30
    lda.l !CV_AIR_INIT
    cmp #$02
    bne +
    jmp .air_move
+
    cmp #$01
    bne +
    jmp .air_hijack
+

    ;; State 0: at frame 2, despawn turrets ($16C0/$1700) and init $1500/$1540/$1580 via $82:CCF7
    rep #$20
    lda.l !CV_FRAME
    cmp #$0002
    bcs +
    sep #$30
    rts
+
    sep #$20
    lda #$00
    sta.l $7E16C0
    sta.l $7E1700

    lda #$00
    sta.l !CV_SLOT_I
.air_sp_lp:
    sep #$30
    lda.l !CV_SLOT_I
    rep #$30
    and #$00FF
    asl #6
    clc : adc #$1500
    tax
    lda #$0000
    ldy #$0020
.az:
    sta.l $7E0000,x
    inx : inx
    dey
    bne .az
    txa : sec : sbc #$0040 : tax
    sep #$20
    lda #$80 : sta.l $7E0000,x
    lda #$F7 : sta.l $7E0001,x
    lda #$CC : sta.l $7E0002,x
    lda #$02 : sta.l $7E0003,x
    lda #80  : sta.l $7E0014,x
    lda #$00 : sta.l $7E0030,x
    sep #$30
    lda.l !CV_SLOT_I
    inc a
    sta.l !CV_SLOT_I
    cmp #$03
    bcc .air_sp_lp

    lda #$01
    sta.l !CV_AIR_INIT
    rts

    ;; State 1: wait for $82:CCF7 init to finish on slot 0, then convert all 3 to 10-HP air transports!
.air_hijack:
    sep #$20
    lda.l $7E1501
    cmp #$F7
    bne +
    rts
+
    lda #$00
    sta.l !CV_SLOT_I
.ah_lp:
    sep #$30
    lda.l !CV_SLOT_I
    rep #$30
    and #$00FF
    asl #6
    clc : adc #$1500
    tax
    sep #$20
    lda #$C8 : sta.l $7E0000,x      ; active + collidable
    lda #$64 : sta.l $7E0001,x      ; $84:C764 draw handler
    lda #$C7 : sta.l $7E0002,x
    lda #$04 : sta.l $7E0003,x
    lda #$73 : sta.l $7E0004,x      ; $84:C773 stock truck damage/kill-dec ($14F0)!
    lda #$C7 : sta.l $7E0005,x
    lda #$04 : sta.l $7E0006,x
    lda #10  : sta.l $7E0008,x      ; 10 HP airborne transport
    lda #$26 : sta.l $7E0027,x      ; military teal/silver transport palette
    sep #$30
    lda.l !CV_SLOT_I
    inc a
    sta.l !CV_SLOT_I
    cmp #$03
    bcc .ah_lp

    lda #$02
    sta.l !CV_AIR_INIT

.air_move:
    sep #$30
    lda #$00
    sta.l !CV_SLOT_I
.am_lp:
    sep #$30
    lda.l !CV_SLOT_I
    rep #$30
    and #$00FF
    asl a
    tay
    lda.l !CV_SLOT_I
    and #$00FF
    asl #6
    clc : adc #$1500
    tax

    sep #$20
    lda.l $7E0000,x
    bpl .am_next
    lda.l $7E0001,x
    cmp #$64
    bne .am_next

    rep #$20
    lda.l !CV_FRAME
    lsr #3
    clc : adc.l !CV_SLOT_I
    and #$000F
    phx
    tax
    sep #$20
    lda.w cv_sin16,x
    rep #$20
    and #$00FF
    bit #$0080
    beq .axp
    ora #$FF00
.axp:
    clc : adc.w cv_air_bx,y
    plx
    sta.l $7E0011,x

    rep #$20
    lda.l !CV_FRAME
    lsr #2
    clc : adc.l !CV_SLOT_I
    clc : adc.l !CV_SLOT_I
    and #$000F
    phx
    tax
    sep #$20
    lda.w cv_sin16,x
    rep #$20
    and #$00FF
    bit #$0080
    beq .ayp
    ora #$FF00
.ayp:
    clc : adc.w cv_air_by,y
    plx
    sta.l $7E0014,x

.am_next:
    sep #$30
    lda.l !CV_SLOT_I
    inc a
    sta.l !CV_SLOT_I
    cmp #$03
    bcs +
    jmp .am_lp
+
    rts


;; ================= Convoy Economy Routines (Bank $A0) =================

cv_brank_tbl:
    dw !CV_BRANK_S, !CV_BRANK_A, !CV_BRANK_B, !CV_BRANK_C, !CV_BRANK_D

;; ---- EX clock init ($84:C643): 35.00s in ENHANCED, stock 43.00s in SKIP/STANDARD ----
cv_clock_init:
    sep #$20
    jsr cv_opt_get
    cmp #$02
    beq .enh
    lda #$43
    bra .st
.enh:
    lda #!CV_EX_CLOCK
.st:
    sta $33
    rtl

;; ---- EX clock expiry ($84:C668): timeout sets Enemy Resupplied in ENHANCED ----
cv_clock_expire:
    sep #$20
    lda #$88
    sta.l $7E00AB
    sta.l $7E00B2
    lda.l $7E00A7
    bne .done
    jsr cv_opt_get
    cmp #$02
    bne .done
    lda #$01
    sta.l !CV_RESUP
    lda.l !CV_RESUP_C
    cmp #$FF
    beq .done
    inc a
    sta.l !CV_RESUP_C
.done:
    rtl

;; ---- ENHANCED Hold-SELECT skip tail ($8B:FFBF): $0 + Enemy Resupplied; SKIP/STANDARD unchanged ----
cv_skip_finish:
    sep #$20
    lda #$88
    sta.b $AB
    lda.l $7E00A7
    bne .done
    jsr cv_opt_get
    cmp #$02
    bne .done
    lda #$88
    sta.l $7E00B2           ; NO BONUS ($0, 0 pts)
    lda #$01
    sta.l !CV_RESUP
    lda.l !CV_RESUP_C
    cmp #$FF
    beq .done
    inc a
    sta.l !CV_RESUP_C
.done:
    rtl

;; ---- Overworld map convoy appearance roll ($84:D410) ----
;; Entered via JML with m8 x8, X = map slot ($31), DB = $7E/$84, DP = object slot.
cv_map_spawn_roll:
    sep #$30
    lda.l $7E0F20
    cmp #$03
    bcc .not_final
    jml $84D470             ; final phase: kill convoy icon (stock)
.not_final:
    lda.l $7E00A7
    beq +
    jml $84D417
+   jsr cv_opt_get
    cmp #$02
    beq +
    jml $84D417             ; SKIP / STANDARD: 100% stock guaranteed spawn
+

    ;; ENHANCED: campaign-weighted procgen appearance roll
    phx : phy : phb
    phk : plb
    ;; Ensure !CV_RNG is seeded (honoring !CV_FORCE/$A5 + !CV_FSEED for deterministic tests)
    lda.l !CV_FORCE
    cmp #$A5
    bne .live_rng
    rep #$20
    lda.l !CV_RNG
    bne .do_roll
    lda.l !CV_FSEED
    bne .seed_ok
    lda #$0001
    bra .seed_ok
.live_rng:
    rep #$20
    lda.l !CV_RNG
    bne .do_roll
    lda.l $7E001A
    eor.l !CV_ENT
    eor.l $7E00CC
    clc : adc #$9E37
    bne .seed_ok
    lda #$ACE1
.seed_ok:
    sta.l !CV_RNG
.do_roll:
    jsr cv_rand16           ; A (16-bit) = next xorshift16
    sep #$20
    sta.l !CV_MAP_ROLL      ; low byte 0..255
    ;; Select threshold by cleared stages ($00AE)
    lda.l $7E00AE
    cmp #$03
    bcc .thr_early
    cmp #$06
    bcc .thr_mid
    lda #!CV_APP_LATE
    bra .cmp_thr
.thr_early:
    lda #!CV_APP_EARLY
    bra .cmp_thr
.thr_mid:
    lda #!CV_APP_MID
.cmp_thr:
    sta.l !CV_TMP0
    lda.l !CV_MAP_ROLL
    cmp.l !CV_TMP0
    bcs .withhold
    ;; Roll passed -> spawn convoy!
    lda #$01
    sta.l !CV_MAP_OK
    plb : ply : plx
    jml $84D417

.withhold:
    ;; Roll failed -> withhold convoy this turn (hidden & unselectable, retries next map turn)
    lda #$00
    sta.l !CV_MAP_OK
    plb : ply : plx
    lda #$FF
    sta.l $7E0F6A,x
    lda.l $7E0F24,x
    ora #$40
    sta.l $7E0F24,x
    stz $00
    rtl

.allow_stock:
    jml $84D417

;; ---- Overworld map convoy reached destination uncontested ($84:D4AE) ----
cv_map_missed:
    sep #$30
    lda.l $7E0F24,x
    ora #$40
    sta.l $7E0F24,x
    lda #$FF
    sta.l $7E0F6A,x
    lda.l $7E00A7
    bne .stock_respawn
    jsr cv_opt_get
    cmp #$02
    bne .stock_respawn
    ;; ENHANCED: enemy resupplied! Don't immediately respawn; next map turn will roll
    lda #$01
    sta.l !CV_RESUP
    lda.l !CV_RESUP_C
    cmp #$FF
    beq +
    inc a
    sta.l !CV_RESUP_C
+   stz $00
    rtl
.stock_respawn:
    jml $84D417

;; ---- Universal enemy template HP & damage scale ($83:FA63) ----
;; Entered with m8 x8, X = hp index, Y = dmg index, DP = enemy object slot. Preserves X, Y.
cv_enemy_scale:
    ;; Caller's DB is $81 (enemy HP/dmg tables at $81:B93D / $81:B941); keep DB untouched!
    lda.l !CV_RESUP
    beq .stock
    lda.l $7E00AF
    cmp #$09
    beq .stock              ; penalty applies to next non-EX stage
    lda.l $7E00A7
    bne .stock
    jsr cv_opt_get
    cmp #$02
    bne .stock

    ;; Resupplied: HP += max(1, HP >> !CV_RESUP_HP_SH), cap $FF
    lda $B93D,x
    sta.l !CV_TMP0
    lsr #!CV_RESUP_HP_SH
    bne .hp_add
    lda #$01
.hp_add:
    clc
    adc.l !CV_TMP0
    bcc .hp_ok
    lda #$FF
.hp_ok:
    sta $08

    ;; Resupplied: damage += !CV_RESUP_DMG, cap $0F
    lda $B941,y
    clc
    adc #!CV_RESUP_DMG
    cmp #$10
    bcc .dmg_ok
    lda #$0F
.dmg_ok:
    sta $0A
    rtl

.stock:
    lda $B93D,x
    sta $08
    lda $B941,y
    sta $0A
    rtl

;; ---- ENHANCED EX lethality tick: accelerate turrets + live cargo truck aimed anti-air shots ----
cv_lethality_tick:
    sep #$30
    ;; 1. Accelerate stock EX turrets ($16C0, $1700) shot cooldown ($32)
    lda.l !CV_FRAME
    and #!CV_TURRET_ACCEL
    bne .do_trucks
    lda.l $7E16C0
    bpl .t2
    lda.l $7E16F2           ; $16C0 + $32 (cooldown)
    cmp #$02
    bcc .t2
    dec a
    sta.l $7E16F2
.t2:
    lda.l $7E1700
    bpl .do_trucks
    lda.l $7E1732           ; $1700 + $32 (cooldown)
    cmp #$02
    bcc .do_trucks
    dec a
    sta.l $7E1732

.do_trucks:
    ;; 2. Live cargo trucks ($1500/$1540/$1580) fire aimed anti-air shots every !CV_TRK_FIRE_CD frames
    lda.l !CV_TRK_FCD
    beq .try_fire
    dec a
    sta.l !CV_TRK_FCD
    rts
.try_fire:
    lda #!CV_TRK_FIRE_CD
    sta.l !CV_TRK_FCD
    ;; Try up to 3 trucks starting from !CV_TRK_NXT
    lda #$03
    sta.l !CV_TMP2
.trk_scan:
    lda.l !CV_TRK_NXT
    inc a
    cmp #$03
    bcc +
    lda #$00
+   sta.l !CV_TRK_NXT
    ;; Compute slot addr: $1500 + idx * $40
    rep #$30
    and #$00FF
    asl #6
    clc : adc #$1500
    tax
    sep #$20
    lda.l $7E0000,x
    bpl .next_trk           ; inactive
    bit #$40
    bne .next_trk           ; off-screen
    lda.l $7E0001,x
    cmp #$64                ; $84:C764 live truck/transport handler
    bne .next_trk
    ;; Found live on-screen truck! Copy X/Y to !CV_TMP0/!CV_TMP1 and fire
    rep #$20
    lda.l $7E0011,x
    sta.l !CV_TMP0
    lda.l $7E0014,x
    sec : sbc #$0008        ; fire from top of truck cab
    sta.l !CV_TMP1
    sep #$30
    jsr cv_spawn_aimed_bullet
    rts
.next_trk:
    sep #$30
    lda.l !CV_TMP2
    dec a
    sta.l !CV_TMP2
    bne .trk_scan
    rts

;; ---- Spawn a stock aimed enemy bullet ($82:98DC) from (!CV_TMP0, !CV_TMP1) toward player ($1011, $1014) ----
;; Preserves DP/DB; enters/exits m8 x8.
cv_spawn_aimed_bullet:
    php : phb
    jsl $83F9F1             ; allocate enemy bullet slot -> X (16-bit, $1AC0..$1FC0), Z=1 if found
    bne .full
    ;; Compute 32-direction aim angle via $83:FD6C (from=$0020/$0022, to=$0024/$0026)
    rep #$20
    lda.l !CV_TMP0
    sta.l $7E0011,x
    sta.l $7E0020
    lda.l !CV_TMP1
    sta.l $7E0014,x
    sta.l $7E0022
    lda.l $7E1011
    sta.l $7E0024
    lda.l $7E1014
    sta.l $7E0026
    phx
    jsl $83FD6C             ; returns aim angle in A (0..$1E, m8/x8)
    plx
    sep #$20
    and #$1E
    sta.l $7E000D,x
    sta.l $7E0031,x
    rep #$20
    lda #!CV_BULLET_SPD
    sta.l $7E000E,x
    lda #$98DC
    sta.l $7E0001,x
    sep #$20
    lda #$02
    sta.l $7E0003,x
    lda #$80
    sta.l $7E0000,x
.full:
    plb : plp
    sep #$30
    rts

print "convoy: bankA0 $A0:8000-", hex(pc())
