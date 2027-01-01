;; U.N. Squadron DX — Convoy Side-Mission Overhaul (Phase 1)
;; Lives in expanded 2 MB FastROM bank $A0 ($A0:8000+), with minimal hooks in banks $80/$83/$84.
;; See docs/convoy-overhaul.md for full architecture, reverse-engineered map, and WRAM layout.
lorom

;; ================= WRAM ($7EF940-$7EF987, disjoint from rumble/lrsel/cargoskip/quips/mccoy/debrief) =================
!CV_SIG    = $7EF940        ; $C5 signature (guards power-on WRAM garbage)
!CV_VER    = $7EF941        ; $01 struct version
!CV_SEED   = $7EF942        ; 16-bit active seed for this EX run
!CV_RNG    = $7EF944        ; 16-bit xorshift PRNG state
!CV_FORCE  = $7EF946        ; $A5 = use !CV_FSEED instead of live entropy (deterministic tests)
!CV_FSEED  = $7EF947        ; 16-bit forced seed
!CV_VAR    = $7EF949        ; variant ID (0 = Canyon Run)
!CV_HITS   = $7EF94A        ; player hits taken in EX (sat $FF)
!CV_SP     = $7EF94B        ; special weapons fired in EX (sat $FF)
!CV_BKILL  = $7EF94C        ; bounty jets destroyed in EX
!CV_BSPWN  = $7EF94D        ; bounty jets spawned in EX
!CV_LEGIT  = $7EF94E        ; 1 if cleared via legit 3rd cargo kill ($84:C795), 0 if cargoskip
!CV_RANK   = $7EF94F        ; 0=S, 1=A, 2=B, 3=C, 4=D, $FF=none/skip/timeout
!CV_BTIME  = $7EF950        ; 16-bit BCD time bonus ($100 units, mult of $10)
!CV_BHIT   = $7EF952        ; 16-bit BCD no-hit bonus
!CV_BSP    = $7EF954        ; 16-bit BCD ordnance bonus
!CV_BJET   = $7EF956        ; 16-bit BCD bounty-kill bonus
!CV_BTOT   = $7EF958        ; 16-bit BCD total bonus money added to $0F06
!CV_FRAME  = $7EF95A        ; 16-bit EX elapsed game frames
!CV_ENT    = $7EF95C        ; 16-bit persistent rolling entropy across runs
!CV_PSTYLE = $7EF95E        ; generated pillar style index (0..7)
!CV_PGAP_T = $7EF95F        ; generated gap top row (0 if solid, else 14..18)
!CV_PGAP_H = $7EF960        ; generated gap height in tiles (0 if solid, else 6..7)
!CV_PTOP   = $7EF961        ; generated pillar top row (11..20)
!CV_PWID   = $7EF962        ; generated pillar width in tiles (4..6)
!CV_PSEQ   = $7EF963        ; next bounty schedule entry index (0..6)
!CV_BSCHED = $7EF964        ; 6 entries x 4 bytes: {frame_lo, frame_hi, y_px, side} ($7EF964-$7EF97B)
!CV_BSLOTS = $7EF97C        ; 2 x 16-bit live bounty enemy slot addrs ($7EF97C-$7EF97F)
!CV_TMP0   = $7EF980        ; 16-bit scratch
!CV_TMP1   = $7EF982        ; 16-bit scratch
!CV_TMP2   = $7EF984        ; 16-bit scratch
!CV_TMP3   = $7EF986        ; 16-bit scratch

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
    cmp #$01
    beq .done
.wipe:
    ;; Preserve forced test seed if pre-poked before boot (!CV_FORCE == $A5)
    lda.l !CV_FORCE
    pha
    lda.l !CV_FSEED
    pha
    lda.l !CV_FSEED+1
    pha
    ldx #$00
    lda #$00
.wloop:
    sta.l $7EF940,x
    inx
    cpx #$50
    bne .wloop
    pla : sta.l !CV_FSEED+1
    pla : sta.l !CV_FSEED
    pla : cmp #$A5 : bne .no_keep_force
    sta.l !CV_FORCE
.no_keep_force:
    lda #$C5
    sta.l !CV_SIG
    lda #$01
    sta.l !CV_VER
    lda #$3C
    sta.l !CV_ENT
    lda #$5A
    sta.l !CV_ENT+1
    lda #$FF
    sta.l !CV_RANK
.done:
    plp
    rtl

;; ---- 16-bit Xorshift798 PRNG (A16 -> A16, never 0) ----
;; Caller must be rep #$20. Uses !CV_TMP0.
cv_rng16:
    lda.l !CV_RNG
    bne .nz
    lda #$ACE1
.nz:
    sta.l !CV_TMP0
    asl #7
    eor.l !CV_TMP0
    sta.l !CV_TMP0
    xba
    and #$00FF
    lsr
    eor.l !CV_TMP0
    sta.l !CV_TMP0
    xba
    and #$FF00
    eor.l !CV_TMP0
    bne .ok
    lda #$ACE1
.ok:
    sta.l !CV_RNG
    rts

;; ---- Stage init ($80:E71B, right after $7F:0000 tilemap & $7E:A000 collision map are built) ----
cv_stage_init:
    sep #$30
    lda $AF
    cmp #$09
    beq .is_ex
    cmp #$0A                ; restore stock compare flags for $80:E721 BNE
    rtl

.is_ex:
    phb : phx : phy
    lda.l !CV_SIG
    cmp #$C5
    bne .init_sig
    lda.l !CV_VER
    cmp #$01
    beq .sig_ok
.init_sig:
    ldx #$00
    lda #$00
.sloop:
    sta.l $7EF940,x
    inx
    cpx #$50
    bne .sloop
    lda #$C5
    sta.l !CV_SIG
    lda #$01
    sta.l !CV_VER
    lda #$3C
    sta.l !CV_ENT
    lda #$5A
    sta.l !CV_ENT+1
.sig_ok:
    ;; Zero per-run stats
    lda #$00
    sta.l !CV_VAR
    sta.l !CV_HITS
    sta.l !CV_SP
    sta.l !CV_BKILL
    sta.l !CV_BSPWN
    sta.l !CV_LEGIT
    sta.l !CV_PSEQ
    sta.l !CV_FRAME    : sta.l !CV_FRAME+1
    sta.l !CV_BTIME    : sta.l !CV_BTIME+1
    sta.l !CV_BHIT     : sta.l !CV_BHIT+1
    sta.l !CV_BSP      : sta.l !CV_BSP+1
    sta.l !CV_BJET     : sta.l !CV_BJET+1
    sta.l !CV_BTOT     : sta.l !CV_BTOT+1
    sta.l !CV_BSLOTS   : sta.l !CV_BSLOTS+1
    sta.l !CV_BSLOTS+2 : sta.l !CV_BSLOTS+3
    lda #$FF
    sta.l !CV_RANK

    ;; Seed PRNG: forced seed if !CV_FORCE == $A5, else rolling entropy + frame/pad
    lda.l !CV_FORCE
    cmp #$A5
    bne .live_seed
    rep #$20
    lda.l !CV_FSEED
    bne .seed_set
    lda #$0001
    bra .seed_set
.live_seed:
    rep #$20
    lda.l !CV_ENT
    clc
    adc #$9E37
    eor $0069
    eor $009B
    ora #$0001
    sta.l !CV_ENT
.seed_set:
    sta.l !CV_SEED
    sta.l !CV_RNG
    jsr cv_rng16            ; warm up 1 step

    jsr cv_gen_bounty
    jsr cv_gen_pillar

    sep #$30
    ply : plx : plb
    lda $AF
    cmp #$0A                ; EX ($09) != $0A -> Z=0 for $80:E721 BNE
    rtl

;; ---- Generate 6 bounty jet spawns into !CV_BSCHED ----
cv_gen_bounty:
    rep #$20
    sep #$10
    jsr cv_rng16
    and #$003F
    clc
    adc #$0096              ; first spawn at frame 150..213 (~2.5..3.5 s)
    sta.l !CV_TMP1
    ldx #$00
.bloop:
    lda.l !CV_TMP1
    sta.l !CV_BSCHED,x
    jsr cv_rng16
    and #$005F
    clc
    adc #$0038              ; y in $38..$97 (safe band)
    sep #$20
    sta.l !CV_BSCHED+2,x
    xba
    and #$01                ; side 0 (right) or 1 (left)
    sta.l !CV_BSCHED+3,x
    rep #$20
    jsr cv_rng16
    and #$003F
    clc
    adc #$00B4              ; +180..243 frames (3.0..4.0 s)
    clc
    adc.l !CV_TMP1
    sta.l !CV_TMP1
    inx : inx : inx : inx
    cpx #24
    bne .bloop
    rts

;; ---- Pillar Archetype Table (8 strictly passable patterns) ----
;; Each entry (4 B): top_row, width (4..6), gap_top (0=solid), gap_height (0=solid, >=6 if gapped)
cv_pillar_tbl:
    db 17, 6,  0, 0         ; 0: stock-like medium solid
    db 20, 6,  0, 0         ; 1: low wide mound
    db 14, 4,  0, 0         ; 2: tall narrow spire
    db 15, 5,  0, 0         ; 3: tall solid monolith
    db 11, 6, 14, 6         ; 4: high-gap archway (rows 14..19 open, 48px)
    db 11, 6, 16, 6         ; 5: mid-gap archway  (rows 16..21 open, 48px)
    db 12, 5, 18, 6         ; 6: low-gap archway  (rows 18..23 open, 48px)
    db 11, 4, 15, 7         ; 7: wide-gap tall arch (rows 15..21 open, 56px)

cv_rock_cap:
    dw $11BA, $1A91, $1A92, $1A93, $1A94, $1A95
cv_rock_body:
    dw $1AC0, $1ED1, $1E7B, $1E6C, $1E6D, $1AD5
cv_rock_base:
    dw $1F00, $1F01, $1F02, $1F03, $1F04, $1F05

cv_col_mask_tbl:
    dw $1800, $3800, $7800  ; width 4, 5, 6 collision masks

;; ---- Generate varied pillar into $7F:4800 (visual) and $7E:B000 (collision) ----
cv_gen_pillar:
    rep #$20
    jsr cv_rng16
    sep #$30
    and #$07
    sta.l !CV_PSTYLE
    asl #2
    tax
    lda.l cv_pillar_tbl,x
    sta.l !CV_PTOP
    lda.l cv_pillar_tbl+1,x
    sta.l !CV_PWID
    lda.l cv_pillar_tbl+2,x
    sta.l !CV_PGAP_T
    lda.l cv_pillar_tbl+3,x
    sta.l !CV_PGAP_H

    ;; Copy clean desert canyon Screen 02 ($7F:1000) -> Screen 09 ($7F:4800)
    rep #$30
    ldx #$0000
.cp_scr:
    lda.l $7F1000,x
    sta.l $7F4800,x
    inx : inx
    cpx #$0800
    bne .cp_scr

    ;; Lookup collision bitmask for width 4..6 -> !CV_TMP3
    sep #$20
    lda.l !CV_PWID
    sec
    sbc #$04
    asl
    rep #$30
    and #$00FF
    tax
    lda.l cv_col_mask_tbl,x
    sta.l !CV_TMP3

    ;; Loop rows r = 11..25
    sep #$20
    lda #11
    sta.l !CV_TMP1
.row_loop:
    lda.l !CV_TMP1
    cmp #25
    bcs .skip_col_clr
    rep #$30
    and #$00FF
    asl #7
    tax
    lda.l $7EB010,x
    and #$03FF
    sta.l $7EB010,x
    lda.l $7EB01C,x
    and #$03FF
    sta.l $7EB01C,x
    sep #$20
.skip_col_clr:
    lda.l !CV_TMP1
    cmp.l !CV_PTOP
    bcs .ge_top
    jmp .next_row
.ge_top:
    lda.l !CV_PGAP_H
    beq .is_solid
    lda.l !CV_TMP1
    cmp.l !CV_PGAP_T
    bcc .is_solid
    lda.l !CV_PGAP_T
    clc
    adc.l !CV_PGAP_H
    sta.l !CV_TMP2
    lda.l !CV_TMP1
    cmp.l !CV_TMP2
    bcs .is_solid
    jmp .next_row           ; inside threadable gap -> air

.is_solid:
    lda.l !CV_TMP1
    cmp #25
    bcs .draw_tiles
    rep #$30
    and #$00FF
    asl #7
    tax
    lda.l $7EB010,x
    ora.l !CV_TMP3
    sta.l $7EB010,x
    lda.l $7EB01C,x
    ora.l !CV_TMP3
    sta.l $7EB01C,x
    sep #$20

.draw_tiles:
    rep #$20
    lda #cv_rock_body
    sta.l !CV_TMP0
    sep #$20
    lda.l !CV_TMP1
    cmp.l !CV_PTOP
    beq .use_cap
    cmp #25
    beq .use_base
    lda.l !CV_PGAP_H
    beq .do_draw
    lda.l !CV_PGAP_T
    clc
    adc.l !CV_PGAP_H
    cmp.l !CV_TMP1
    beq .use_cap
    lda.l !CV_PGAP_T
    dec
    cmp.l !CV_TMP1
    bne .do_draw
.use_base:
    rep #$20
    lda #cv_rock_base
    sta.l !CV_TMP0
    sep #$20
    bra .do_draw
.use_cap:
    rep #$20
    lda #cv_rock_cap
    sta.l !CV_TMP0
    sep #$20

.do_draw:
    ;; Set DB = $A0 so we can read (0,y) from bank $A0 while writing $7F:4800,x
    phb
    lda #$A0
    pha
    plb
    rep #$30
    lda.l !CV_TMP1
    and #$00FF
    asl #6
    clc
    adc #$0014                 ; col 10 * 2
    tax                     ; X = offset into $7F:4800
    lda.l !CV_PWID
    and #$00FF
    sta.l !CV_TMP2
    lda.l !CV_TMP0
    tay                     ; Y = ROM addr in bank $A0
.tloop:
    lda $0000,y             ; reads $A0:0000+Y (DB=$A0)
    sta.l $7F4800,x
    iny : iny
    inx : inx
    lda.l !CV_TMP2
    dec
    sta.l !CV_TMP2
    bne .tloop
    sep #$20
    plb

.next_row:
    lda.l !CV_TMP1
    inc
    sta.l !CV_TMP1
    cmp #26
    bcs .pillar_done
    jmp .row_loop
.pillar_done:
    rts

;; ---- Player hit hook ($84:E1D5) ----
cv_hit:
    jsl !PREV_HIT
    php
    sep #$20
    lda $00AF
    cmp #$09
    bne .done
    lda $00AB
    bne .done
    lda.l !CV_HITS
    cmp #$FF
    beq .done
    inc
    sta.l !CV_HITS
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
    lda $00AF
    cmp #$09
    bne .done
    lda $00AB
    bne .done
    lda.l !CV_SP
    cmp #$FF
    beq .done
    inc
    sta.l !CV_SP
.done:
    plp
    rtl

;; ---- EX per-frame tick ($84:C652): bounty jet scheduler + gold palette ----
cv_ex_tick:
    php : phb : phx : phy
    rep #$20
    lda.l !CV_FRAME
    inc
    sta.l !CV_FRAME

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
    inc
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
    inc : inc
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
    inc
    sta.l !CV_PSEQ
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
    ldx #$1740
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
    inc
    sta.l !CV_BSPWN

.tick_done:
    sep #$30
    ply : plx : plb : plp
    rep #$20
    sec
    sed
    lda $31
    rtl

;; ---- Money reward queue hook ($83:FE30): count bounty jet kills ----
cv_money_q:
    php                     ; stock instruction at $83:FE30 (saved for $83:FE40 PLP!)
    sep #$20
    pha                     ; save 8-bit money table index
    lda $00AF
    cmp #$09
    bne .mq_orig
    lda $00AB
    bne .mq_orig
    rep #$30
    txa
    cmp.l !CV_BSLOTS
    beq .hit0
    cmp.l !CV_BSLOTS+2
    beq .hit1
    tdc
    cmp.l !CV_BSLOTS
    beq .hit0
    cmp.l !CV_BSLOTS+2
    bne .mq_orig
.hit1:
    lda #$0000
    sta.l !CV_BSLOTS+2
    bra .inc_bkill
.hit0:
    lda #$0000
    sta.l !CV_BSLOTS
.inc_bkill:
    sep #$20
    lda.l !CV_BKILL
    cmp #$FF
    beq .mq_orig
    inc
    sta.l !CV_BKILL
.mq_orig:
    sep #$30
    pla                     ; restore 8-bit money table index
    ldx $00C4               ; stock instruction at $83:FE33
    jml $83FE36             ; continue stock $83:FE36

;; ---- Results screen bonus & rank ($80:D09E) ----
cv_results:
    sep #$20
    lda $AF
    cmp #$09
    beq .r_ex
    jmp .res_exit
.r_ex:
    lda.l !CV_LEGIT
    bne .r_go
    jmp .res_exit           ; hold-SELECT skip -> stock base $20k only, no bonuses/rank
.r_go:
    phx : phy
    lda #$00
    sta.l !CV_TMP0          ; rank points (0..9)

    ;; 1. Time bonus from frozen clock $14F3 (BCD seconds left)
    rep #$20
    lda #$0000
    sta.l !CV_BTIME
    sep #$20
    lda.l $7E14F3
    cmp #$28
    bcc .t18
    rep #$20
    lda #$0060
    sta.l !CV_BTIME
    sep #$20
    lda #$03
    bra .t_add
.t18:
    cmp #$18
    bcc .t08
    rep #$20
    lda #$0040
    sta.l !CV_BTIME
    sep #$20
    lda #$02
    bra .t_add
.t08:
    cmp #$08
    bcc .t_done
    rep #$20
    lda #$0020
    sta.l !CV_BTIME
    sep #$20
    lda #$01
.t_add:
    clc
    adc.l !CV_TMP0
    sta.l !CV_TMP0
.t_done:

    ;; 2. No-Hit bonus from !CV_HITS
    rep #$20
    lda #$0000
    sta.l !CV_BHIT
    sep #$20
    lda.l !CV_HITS
    bne .h1
    rep #$20
    lda #$0040
    sta.l !CV_BHIT
    sep #$20
    lda #$03
    bra .h_add
.h1:
    cmp #$01
    bne .h_done
    rep #$20
    lda #$0020
    sta.l !CV_BHIT
    sep #$20
    lda #$01
.h_add:
    clc
    adc.l !CV_TMP0
    sta.l !CV_TMP0
.h_done:

    ;; 3. Ordnance bonus from !CV_SP
    rep #$20
    lda #$0000
    sta.l !CV_BSP
    sep #$20
    lda.l !CV_SP
    beq .sp_done
    cmp #$03
    bcc .sp1
    rep #$20
    lda #$0030
    sta.l !CV_BSP
    sep #$20
    lda #$02
    bra .sp_add
.sp1:
    rep #$20
    lda #$0010
    sta.l !CV_BSP
    sep #$20
    lda #$01
.sp_add:
    clc
    adc.l !CV_TMP0
    sta.l !CV_TMP0
.sp_done:

    ;; 4. Bounty-kill bonus from !CV_BKILL (+$1,000 each, cap 4; +1 rank pt if >=1)
    rep #$20
    lda #$0000
    sta.l !CV_BJET
    sep #$20
    lda.l !CV_BKILL
    beq .bj_done
    cmp #$04
    bcc .bj_ok
    lda #$04
.bj_ok:
    asl #4
    sta.l !CV_BJET
    lda.l !CV_TMP0
    inc
    sta.l !CV_TMP0
.bj_done:

    ;; Sum all 4 bonuses in 16-bit BCD -> !CV_BTOT, add to stock $0F06
    rep #$20
    sed
    clc
    lda.l !CV_BTIME
    adc.l !CV_BHIT
    adc.l !CV_BSP
    adc.l !CV_BJET
    sta.l !CV_BTOT
    clc
    adc $0F06
    sta $0F06
    cld

    ;; Compute rank from !CV_TMP0 (0..9 -> S/A/B/C/D = 0..4)
    sep #$20
    lda.l !CV_TMP0
    cmp #7
    bcs .rk_s
    cmp #5
    bcs .rk_a
    cmp #3
    bcs .rk_b
    cmp #1
    bcs .rk_c
    lda #4
    bra .rk_set
.rk_s:
    lda #0 : bra .rk_set
.rk_a:
    lda #1 : bra .rk_set
.rk_b:
    lda #2 : bra .rk_set
.rk_c:
    lda #3
.rk_set:
    sta.l !CV_RANK

    ;; Add score bonus by rank (S=+$50..D=+$10 BCD)
    lda #5
    sec
    sbc.l !CV_RANK
    asl #4
    rep #$20
    and #$00FF
    sed
    clc
    adc $0F04
    sta $0F04
    cld

    jsr cv_draw_results_ui

    sep #$30
    ply : plx
.res_exit:
    sep #$20
    ldy #$08
    rtl

;; ---- Queue "CONVOY RANK X" and "BONUS $XX000" into $0400 BG3 DMA buffer ----
cv_rank_chars:
    db $53, $41, $42, $43, $44   ; S, A, B, C, D

cv_lbl_rank:
    db $43, $4F, $4E, $56, $4F, $59, $20, $52, $41, $4E, $4B, $20  ; "CONVOY RANK "

cv_lbl_bonus:
    db $42, $4F, $4E, $55, $53, $20, $24   ; "BONUS $"

cv_draw_results_ui:
    phb
    sep #$30
    lda #$A0
    pha
    plb                     ; DB = $A0 so absolute,y reads ROM tables in bank $A0
    ldx $6E
    ;; Line 1: VRAM $4EA9 (row 21, col 9), 13 tiles (26 bytes), pal $21
    lda #$80 : sta $0400,x : inx
    lda #$A9 : sta $0400,x : inx
    lda #$4E : sta $0400,x : inx
    lda #26  : sta $0400,x : inx
    ldy #$00
.l1:
    lda cv_lbl_rank,y
    sta $0400,x : inx
    lda #$24 : sta $0400,x : inx
    iny
    cpy #12
    bne .l1
    lda.l !CV_RANK
    tay
    lda cv_rank_chars,y
    sta $0400,x : inx
    lda #$24 : sta $0400,x : inx

    ;; Line 2: VRAM $4EE9 (row 23, col 9), 12 tiles (24 bytes), pal $25: "BONUS $XX000"
    lda #$80 : sta $0400,x : inx
    lda #$E9 : sta $0400,x : inx
    lda #$4E : sta $0400,x : inx
    lda #24  : sta $0400,x : inx
    ldy #$00
.l2:
    lda cv_lbl_bonus,y
    sta $0400,x : inx
    lda #$28 : sta $0400,x : inx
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

;; ---- Legit cargo-kill decrement ($84:C793): marks !CV_LEGIT=1 when 3rd truck dies ----
cv_cargo_dec:
    sep #$20
    dec $14F0
    bne .not_zero
    pha
    lda #$01
    sta.l !CV_LEGIT
    pla
    lda #$00                ; ensure Z=1 for following BNE $C7AF
.not_zero:
    rtl

print "convoy: bankA0 $A0:8000-", hex(pc())

