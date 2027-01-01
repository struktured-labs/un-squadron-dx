;; U.N. Squadron DX - Commander Saki Vashtal post-mission debriefing.
;; Part of the DX extras layer: assembled by tools/build.py right after asm/quips.asm.
;; See docs/saki-debrief.md for the full spec, grade formula, WRAM map, and dialogue table.

lorom

!QPERF     = $7EF825        ; bit 0 = hit taken, bit 1 = HP reached 1 (owned by quips.asm)
!DFLAG     = $7EF826        ; 0 = inactive, $81 = pending, $01 = active
!DPEND     = $7EF827        ; 1 = stage cleared via $00:D310, run debrief on war-room fade-in
!DBUY_LO   = $7EF828        ; 16-bit BCD total spent at McCoy's shop (units of $100, sat $9999)
!DBUY_HI   = $7EF829
!DBUY_CNT  = $7EF82A        ; buy transaction count (sat $FF)
!DSELL_CNT = $7EF82B        ; sell transaction count (sat $FF)
!DHITS     = $7EF82C        ; player hit count this stage (sat $FF)
!DGRADE    = $7EF82D        ; computed grade index: 0=S, 1=A, 2=B, 3=C, 4=D
!DBUF      = $7EF840        ; 256-byte composed script buffer
!CV_SIG    = $7EF940        ; $C5 when convoy overhaul active
!CV_VAR    = $7EF949        ; convoy variant 0..4
!CV_LEGIT  = $7EF94E        ; 1 if legit convoy clear (0 on skip or poked test)
!CV_RANK   = $7EF94F        ; convoy rank 0..4 (S..D)
!CV_RESUP  = $7EF9F6        ; 1 if Enemy Resupplied active (convoy missed/skipped/escaped)
!CV_RESWAS = $7EF9FE        ; 1 if the just-cleared non-EX stage was resupplied

;; Capture prior quips.asm JSL targets before overwriting so we chain cleanly with zero hardcoded addresses.
!PREV_COLD  = read3($008A5E)
!PREV_ENTER = read3($00BD86)
!PREV_PTR   = read3($00BDB8)
!PREV_READ  = read3($00BDCE)
!PREV_STAGE = read3($04DF15)
!PREV_HIT   = read3($04E1D6)

;; ---- cold boot chain ($00:8A5D)
assert read1($008A5D) == $22, "debrief: $00:8A5D is not JSL"
org $808A5D
    jsl debrief_cold

;; ---- stage start chain ($04:DF14)
assert read1($04DF14) == $22, "debrief: $04:DF14 is not JSL"
org $84DF14
    jsl debrief_stage

;; ---- player hit chain ($04:E1D5) - works on both rumble and non-rumble opt builds
assert read1($04E1D5) == $22, "debrief: $04:E1D5 is not JSL"
org $84E1D5
    jsl debrief_hit

;; ---- McCoy shop entry ($00:B478): LDX #$0A / LDA #$FF (A2 0A A9 FF)
assert read1($00B478) == $A2 && read1($00B479) == $0A && read1($00B47A) == $A9 && read1($00B47B) == $FF, "debrief: unexpected bytes at $00:B478"
org $80B478
    jsl debrief_shop_enter

;; ---- McCoy shop buy ($00:B9F3): REP #$20 / SED / SEC / LDA $D7 (C2 20 F8 38 A5 D7)
assert read1($00B9F3) == $C2 && read1($00B9F4) == $20 && read1($00B9F5) == $F8 && read1($00B9F6) == $38 && read1($00B9F7) == $A5 && read1($00B9F8) == $D7, "debrief: unexpected bytes at $00:B9F3"
org $80B9F3
    jsl debrief_shop_buy
    nop
    nop

;; ---- McCoy shop sell ($00:BA0A): REP #$20 / SED / CLC / LDA $D7 (C2 20 F8 18 A5 D7)
assert read1($00BA0A) == $C2 && read1($00BA0B) == $20 && read1($00BA0C) == $F8 && read1($00BA0D) == $18 && read1($00BA0E) == $A5 && read1($00BA0F) == $D7, "debrief: unexpected bytes at $00:BA0A"
org $80BA0A
    jsl debrief_shop_sell
    nop
    nop

;; ---- real stage clear after pilot quip + plane showcase fade-out ($00:D310): LDA #$B1 / XBA / LDA #$CE
assert read1($00D310) == $A9 && read1($00D311) == $B1 && read1($00D312) == $EB && read1($00D313) == $A9 && read1($00D314) == $CE, "debrief: unexpected bytes at $00:D310"
org $80D310
    jsl debrief_mark_clear
    nop

;; ---- war-room right after fade-in ($00:B2EA): LDA $0F21 (AD 21 0F)
assert read1($00B2EA) == $AD && read1($00B2EB) == $21 && read1($00B2EC) == $0F, "debrief: unexpected bytes at $00:B2EA"
org $80B2EA
    jsr b0_debrief_hook

;; ---- text printer chain ($00:BD85, $00:BD9F, $00:BDB7, 11 read sites)
assert read1($00BD85) == $22 && read1($00BD9F) == $22 && read1($00BDB7) == $22, "debrief: printer hooks missing"
org $80BD85
    jsl debrief_enter
org $80BD9F
    jsl debrief_enter
org $80BDB7
    jsl debrief_ptr

macro drd(addr)
    assert read1(<addr>) == $22, "debrief: expected JSL at printer read"
    org <addr>
    jsl debrief_read
endmacro
%drd($80BDCD)
%drd($80BEB6)
%drd($80BEC3)
%drd($80BED0)
%drd($80BED7)
%drd($80BF2B)
%drd($80BF33)
%drd($80BF3E)
%drd($80BF65)
%drd($80BF77)
%drd($80BF86)

;; ---- bank-0 trampolines ($80:FFA0-$80:FFBF, 32 unused zero bytes below SNES header)
org $80FFA0
    assert read4($00FFA0) == $00000000 && read4($00FFBC) == $00000000, "debrief: $80:FFA0 is not free"
b0_bd85:
    jsr $BD85
    rtl
b0_81b0:
    jsr $81B0
    rtl
b0_bb40:
    jsr $BB40
    rtl
b0_bb3e:
    jsr $BB3E
    rtl
b0_81ca:
    jsr $81CA
    rtl
b0_debrief_hook:
    jsl debrief_run
    lda $0F21
    rts
b0_debrief_end:
    assert b0_debrief_end <= $80FFC0, "debrief: bank 00 trampoline overflow"

;; ---- hooks + runner + composer + tables + text: bank $9F $F600-$FFFF (2560 B unused Capcom tail pad)
org $9FF600
    assert read4($1FF600) == $184AD380 && read4($1FFFFC) == $E9E821D9, "debrief: $9F:F600 is not free"

debrief_cold:
    php
    sep #$20
    lda #$00
    sta.l !DFLAG
    sta.l !DPEND
    sta.l !DBUY_LO
    sta.l !DBUY_HI
    sta.l !DBUY_CNT
    sta.l !DSELL_CNT
    sta.l !DHITS
    sta.l !DGRADE
    plp
    jml !PREV_COLD

debrief_stage:
    php
    sep #$20
    pha
    lda #$00
    sta.l !DHITS
    pla
    plp
    jml !PREV_STAGE

debrief_hit:
    php
    sep #$20
    pha
    lda.l !DHITS
    inc a
    beq .sat
    sta.l !DHITS
.sat:
    pla
    plp
    jml !PREV_HIT

debrief_shop_enter:
    php
    sep #$20
    lda #$00
    sta.l !DBUY_LO
    sta.l !DBUY_HI
    sta.l !DBUY_CNT
    sta.l !DSELL_CNT
    plp
    ldx #$0A                ; displaced
    lda #$FF                ; displaced
    rtl

debrief_shop_buy:
    php
    sep #$20
    lda $84F2,y             ; high BCD byte of price (DBR=$81)
    bne .sat
    rep #$20
    sed
    clc
    lda.l !DBUY_LO
    adc $84F0,y
    bcs .sat16
    sta.l !DBUY_LO
    bra .cnt
.sat:
    rep #$20
.sat16:
    lda #$9999
    sta.l !DBUY_LO
.cnt:
    sep #$20
    cld
    lda.l !DBUY_CNT
    inc a
    beq .done
    sta.l !DBUY_CNT
.done:
    plp
    rep #$20                ; displaced
    sed                     ; displaced
    sec                     ; displaced
    lda $D7                 ; displaced
    rtl

debrief_shop_sell:
    php
    sep #$20
    lda.l !DSELL_CNT
    inc a
    beq .done
    sta.l !DSELL_CNT
.done:
    plp
    rep #$20                ; displaced
    sed                     ; displaced
    clc                     ; displaced
    lda $D7                 ; displaced
    rtl

debrief_mark_clear:
    php
    sep #$20
    lda #$01
    sta.l !DPEND
    ;; Clearing any non-EX stage clears Enemy Resupplied (saving !CV_RESWAS for Saki's debrief line)
    lda.l $7E00AF
    cmp #$09
    beq .dmc_done
    lda.l !CV_RESUP
    sta.l !CV_RESWAS
    lda #$00
    sta.l !CV_RESUP
.dmc_done:
    plp
    lda #$B1                ; displaced
    xba                     ; displaced
    lda #$CE                ; displaced
    rtl

debrief_enter:
    php
    sep #$20
    pha
    lda.l !DFLAG
    bmi .pend
    lda #$00
    sta.l !DFLAG
    bra .done
.pend:
    and #$7F
    sta.l !DFLAG
.done:
    pla
    plp
    jml !PREV_ENTER

debrief_ptr:
    php
    sep #$20
    lda.l !DFLAG
    beq .prev
    rep #$20
    lda #$0000
    plp
    rtl
.prev:
    plp
    jml !PREV_PTR

debrief_read:
    php
    sep #$20
    lda.l !DFLAG
    beq .prev
    lda.l !DBUF,x
    plp
    rtl
.prev:
    plp
    jml !PREV_READ

;; War-room debrief runner, called via b0_debrief_hook at $00:B2EA (8-bit A/X/Y, D=0, DBR=$81).
debrief_run:
    php
    sep #$30
    lda.l !DPEND
    bne .go
    plp
    rtl
.go:
    lda #$00
    sta.l !DPEND
    jsr debrief_compose
    lda #$81
    sta.l !DFLAG
    lda #$2A                ; dummy id; debrief_enter activates !DFLAG=$01
    jsl b0_bd85
    rep #$20
    lda #$B414              ; Saki talking-mouth task
    ldx #$10
    jsl b0_81b0
    lda #$01E0              ; 480-frame timeout
    sta $0F1C
    sep #$20
    lda #$18                ; 24-frame guard against held buttons from quote screen
    jsl b0_bb40
.wait:
    jsl b0_bb3e
    rep #$20
    dec $0F1C
    sep #$20
    beq .end_wait
    lda $9F                 ; new button press: A/B/Start/Y
    and #$D0
    beq .wait
.end_wait:
    ldx #$10
    jsl b0_81ca             ; stop Saki mouth task
    ;; Clear shop tracker after debrief so it cannot go stale
    lda #$00
    sta.l !DBUY_LO
    sta.l !DBUY_HI
    sta.l !DBUY_CNT
    sta.l !DSELL_CNT
    ;; Restore stock war-room prompt ($2A "Select your target area!" or $28 bandits)
    lda #$2A
    ldx $0F21
    beq .prompt
    lda #$28
.prompt:
    jsl b0_bd85
    lda #$04
    jsl b0_bb40
    plp
    rtl


;; ---- composer (same bank $9F)

;; Compose header + grade + 3 commentary blocks into !DBUF ($7EF840).
;; Called via JSR from bank $9F in 8-bit A/X/Y. Sets DBR=$9F temporarily for table reads.
debrief_compose:
    phb
    phk
    plb                     ; DBR = $9F
    ;; 1. Compute grade index (0=S, 1=A, 2=B, 3=C, 4=D)
    lda.l !QPERF
    lsr a
    bcc .gr_s               ; bit 0 clear -> 0 hits -> S
    lsr a
    bcs .gr_danger          ; bit 1 set -> reached 1 HP
    lda.l !DHITS
    cmp #$03
    bcc .gr_a               ; 1-2 hits -> A
    cmp #$06
    bcc .gr_b               ; 3-5 hits -> B
    bra .gr_c               ; 6+ hits, never 1 HP -> C
.gr_danger:
    lda.l !DHITS
    cmp #$08
    bcs .gr_d               ; reached 1 HP and 8+ hits -> D
.gr_c:
    lda #$03
    bra .gr_store
.gr_d:
    lda #$04
    bra .gr_store
.gr_b:
    lda #$02
    bra .gr_store
.gr_a:
    lda #$01
    bra .gr_store
.gr_s:
    lda #$00
.gr_store:
    pha
    lda.l $7E00AF
    cmp #$09
    bne .gr_use_stock
    lda.l $7EF838           ; CONVOY option signature (asm/mapcash.asm)
    cmp #$D3
    bne .gr_opt_enh
    lda.l $7EF837           ; 0 SKIP / 1 STANDARD / 2 ENHANCED
    cmp #$02
    beq .gr_opt_enh
    cmp #$03
    bcc .gr_use_stock       ; SKIP / STANDARD: stock Saki line
.gr_opt_enh:
    lda.l !CV_SIG
    cmp #$C5
    bne .gr_use_stock
    lda.l !CV_LEGIT
    beq .gr_use_stock
    lda.l !CV_RANK
    cmp #$05
    bcs .gr_use_stock
    sta.l !DGRADE
    pla
    bra .gr_done
.gr_use_stock:
    pla
    sta.l !DGRADE
.gr_done:

    ;; 2. Copy static header + grade letter + main box header ($FF-terminated)
    ldx #$00
    ldy #$00
.hdr:
    lda db_hdr,y
    cmp #$FF
    beq .hdr_done
    sta.l !DBUF,x
    inx
    iny
    bra .hdr
.hdr_done:
    lda.l !DGRADE
    tay
    lda db_grades,y
    sta.l !DBUF,x
    inx
    ldy #$00
.mid:
    lda db_mid,y
    cmp #$FF
    beq .mid_done
    sta.l !DBUF,x
    inx
    iny
    bra .mid
.mid_done:

    ;; 3. Append Block 1: Grade verdict (bank $05)
    lda.l !DGRADE
    asl a
    tay
    rep #$20
    lda db_verd_ptrs,y
    sta $00
    sep #$20
    lda #$9F
    sta $02
    jsr db_append
    jsr db_sep

    ;; 4. Append Block 2: Pilot / Plane / Stage modifier
    lda.l $7E00AF
    cmp #$09
    beq .mod_convoy
    lda.l $7E00AE
    cmp #$07
    bcs .mod_late
    lda.l $7E00D2
    cmp #$01
    beq .mod_em_mickey
    cmp #$02
    beq .mod_em_greg
    lda #$05                ; early Shin
    jmp .mod_pick
.mod_em_greg:
    lda #$08                ; early Greg
    jmp .mod_pick
.mod_em_mickey:
    lda.l $7E00D3
    cmp #$02
    beq .mod_em_tom
    lda #$07                ; early Mickey other
    jmp .mod_pick
.mod_em_tom:
    lda #$06                ; early Mickey Tomcat
    jmp .mod_pick
.mod_late:
    lda.l $7E00D2
    cmp #$01
    beq .mod_lt_mickey
    cmp #$02
    beq .mod_lt_greg
    lda #$01                ; late Shin
    jmp .mod_pick
.mod_lt_greg:
    lda #$04                ; late Greg
    jmp .mod_pick
.mod_lt_mickey:
    lda.l $7E00D3
    cmp #$02
    beq .mod_lt_tom
    lda #$03                ; late Mickey other
    jmp .mod_pick
.mod_lt_tom:
    lda #$02                ; late Mickey Tomcat
    jmp .mod_pick
.mod_convoy:
    lda.l $7EF838           ; CONVOY option signature (asm/mapcash.asm)
    cmp #$D3
    bne .mc_opt_enh
    lda.l $7EF837           ; 0 SKIP / 1 STANDARD / 2 ENHANCED
    cmp #$02
    beq .mc_opt_enh
    cmp #$03
    bcc .mc_stock           ; SKIP / STANDARD: stock Saki line
.mc_opt_enh:
    lda.l !CV_SIG
    cmp #$C5
    bne .mc_stock
    lda.l !CV_LEGIT
    bne .mc_legit
    lda.l $7E00B2
    beq .mc_stock
    lda.l !CV_RESUP
    beq .mc_stock
    rep #$20
    lda #db_cv_resup
    sta $00
    sep #$20
    lda #$9F
    sta $02
    jsr db_append
    jsr db_sep
    bra .blk3
.mc_legit:
    lda.l !CV_RANK
    cmp #$05
    bcs .mc_stock
    lda.l !CV_VAR
    cmp #$05
    bcc .mc_vok
    lda #$00
.mc_vok:
    asl a
    pha
    lda.l !CV_RANK
    cmp #$03
    bcc .mc_hi
    pla : inc a : bra .mc_go
.mc_hi:
    pla
.mc_go:
    asl a
    tay
    rep #$20
    lda db_cv_ptrs,y
    sta $00
    sep #$20
    lda #$9F
    sta $02
    jsr db_append
    jsr db_sep
    bra .blk3
.mc_stock:
    lda #$00                ; convoy
.mod_pick:
    tay
    lda.l !CV_RESWAS
    beq .mod_norm
    lda #$00
    sta.l !CV_RESWAS
    rep #$20
    lda #db_resup_clr
    sta $00
    sep #$20
    lda #$9F
    sta $02
    jsr db_append
    jsr db_sep
    bra .blk3
.mod_norm:
    lda db_mod_bank,y
    sta $02
    tya
    asl a
    tay
    rep #$20
    lda db_mod_ptrs,y
    sta $00
    sep #$20
    jsr db_append
    jsr db_sep

.blk3:
    ;; 5. Append Block 3: McCoy shop modifier
    lda.l !DBUY_HI
    cmp #$03
    bcs .sh_heavy
    lda.l !DSELL_CNT
    bne .sh_sell
    lda.l !DBUY_CNT
    beq .sh_lean
    lda #$03                ; standard loadout
    bra .sh_pick
.sh_heavy:
    lda #$00
    bra .sh_pick
.sh_sell:
    lda #$01
    bra .sh_pick
.sh_lean:
    lda #$02
.sh_pick:
    tay
    lda db_shop_bank,y
    sta $02
    tya
    asl a
    tay
    rep #$20
    lda db_shop_ptrs,y
    sta $00
    sep #$20
    jsr db_append

    ;; 6. Terminate script with $06 (END)
    lda #$06
    sta.l !DBUF,x
    plb
    rts

db_sep:
    lda #$2F
    sta.l !DBUF,x
    inx
    rts

db_append:
    ldy #$00
.lp:
    lda [$00],y
    beq .done
    sta.l !DBUF,x
    inx
    iny
    bra .lp
.done:
    rts

db_grades:
    db "SABCD"
db_hdr:
    db $00, $A9, $4E, $16, $04
    db $00, $69, $5A, $16, $08
    db $04, $01, $05, $00, $03, $24
    db "AREA 88   GRADE ", $FF
db_mid:
    db "//", $FF


;; ---- text fragments & pointer tables (same bank $9F)


db_verd_ptrs:
    dw db_v0, db_v1, db_v2, db_v3, db_v4
db_shop_ptrs:
    dw db_s0, db_s1, db_s2, db_s3
db_shop_bank:
    db $9F, $9F, $9F, $9F
db_mod_ptrs:
    dw db_m0, db_m1, db_m2, db_m3, db_m4, db_m5, db_m6, db_m7, db_m8
db_mod_bank:
    db $9F, $9F, $9F, $9F, $9F, $9F, $9F, $9F, $9F

db_v0: db "Flawless sortie./Clean airframe. Rare.", $00
db_v1: db "Disciplined flying./Minimal repair cost.", $00
db_v2: db "Objective met./Tighten your defense.", $00
db_v3: db "Sloppy work up there./Mechanics will bill.", $00
db_v4: db "Limped back alive./Area 88 needs pilots.", $00

db_s0: db "Steep tab at McCoy's./Make that gear count.", $00
db_s1: db "Selling back to McCoy/is your call, pilot.", $00
db_s2: db "No McCoy tab today./Lean sorties save us.", $00


db_m0: db "Supply line severed./Project 4 feels that.", $00
db_m1: db "Contract nears its/end. Stay sharp, Shin", $00
db_m2: db "That Tomcat earns its/keep against them.", $00
db_m3: db "Project 4 closes in./Keep your nerve.", $00
db_m4: db "Heavy war, Greg./Aslan pays survivors.", $00

db_m5: db "Fly for your buyout,/Shin. Not for glory.", $00
db_m6: db "Fine work in the/Tomcat, Simon.", $00
db_m7: db "Keep it sharp, Simon./Airframes cost gold.", $00

db_m8: db "Steady work, Gates./Results earn pay.", $00
db_s3: db "McCoy's tab logged./Fair spend for war.", $00


db_cv_ptrs:
    dw db_cv0h, db_cv0l, db_cv1h, db_cv1l, db_cv2h, db_cv2l, db_cv3h, db_cv3l, db_cv4h, db_cv4l

db_cv0h: db "Canyon convoy erased./Textbook strike run.", $00
db_cv0l: db "Canyon run was rough./Watch the rock walls.", $00
db_cv1h: db "Runners cut off fast./Clean intercept work.", $00
db_cv1l: db "Trucks slipped away./Hit faster next time.", $00
db_cv2h: db "Sharp night raid./Instruments held true.", $00
db_cv2l: db "Dark canyon bit back./Trust your radar.", $00
db_cv3h: db "Gunship escort down./Bold flying, pilot.", $00
db_cv3l: db "That escort pressed/you hard. Stay alert.", $00
db_cv4h: db "Air transports downed./Skies stay Aslan's.", $00
db_cv4l: db "Air convoy gave you/trouble. Lead targets.", $00

db_cv_resup: db "Convoy slipped through./Enemy forces resupplied.", $00
db_resup_clr: db "Resupplied garrison/broken. Well fought.", $00
debrief_end:
    assert debrief_end <= $A00000, "debrief: bank 9F overflow"

print "debrief: b0 $80:FFA0-", hex(b0_debrief_end), " bank9F $9F:F600-", hex(debrief_end)
