;; U.N. Squadron DX - options layer on the OPTION MODE ("MAINTENANCE") screen + in-flight L/R weapon cycling + fire mode.
;; Assemble with asar onto the FastROM ROM (after rumble.asm / opt.asm / cargoskip.asm / dxdefaults.asm if used; all
;; touch disjoint bytes). Define RUMBLE_ROW (asar -DRUMBLE_ROW=1, also for rumble.asm) to get the RUMBLE row.
;;
;; Stock selection (documented in README):
;;   * Special weapons are bought in the shop before a mission; the owned list is $E8-$F2 (weapon id, $FF = empty
;;     slot) with ammo $DD-$E7; $D4 = selected slot ($80+ = none).
;;   * In flight the CHANGE button (OPTION MODE, CONTROL PAD) selects the NEXT slot: $00:FCBA, called every game frame
;;     by the stage task loop $00:C725 (also while paused), on a CHANGE press ($FC bit 5) walks forward over the 11
;;     slots with wrap-around, skipping empty ids ($E8,x bit 7) and empty ammo ($DD,x = 0); if the slot found differs
;;     from $D4: STX $D4, JSL $80:CCF9 (HUD weapon name/icon), sound $3A.
;;   * Pad -> logical input ($00:E16D): $FA = shot $40 / special $80 / change $20 | dpad; $FC = new presses.
;;   * Vulcan fire ($04:E548, every game frame, D = player object): $FA bit 6 is a LEVEL. $3B = hold state, $3C =
;;     cooldown (frames, table $04:F9FB by weapon level $D6), $3D = hold budget ($5A frames). A press with $3C = 0
;;     fires; held: fires each time $3C = 0 until $3D runs out, then nothing until the button is released ($3B = 0).
;;
;; This patch: OPTION MODE gets rows (up/down to reach them between SOUND MODE and EXIT, left/right changes the value,
;; cursor sound $2F), one line each, label at column 8, value at column 19, rows 22-23; EXIT stays at row 26:
;;   FIRE MODE  NORMAL / TURBO / AUTO  (default NORMAL = stock, byte-for-byte the same decisions)
;;                        TURBO: holding the shot button never runs out of hold budget: when the stock budget ($3D)
;;                        is spent the shot input is released for exactly one frame (the stock re-tap) and the shot
;;                        fires again at the stock cooldown rate. AUTO: the same with no button pressed.
;;                        Both go through the stock handler: cooldown, bullet slots and damage are untouched.
;;                        Never in attract / demo ($A7 != 0).
;;   RUMBLE     ON / OFF  (default ON; only with -DRUMBLE_ROW) mutes every rumble send (asm/rumble.asm).
;; and the CONTROL PAD button config gets a 4th row, SP PREV, under SP NEXT (row 16, same layout / font / colours):
;;   VULCAN / S.WEAPON / SP NEXT / SP PREV, cursor GAME LEVEL <-> VULCAN <-> S.WEAPON <-> SP NEXT <-> SP PREV <->
;;   SOUND MODE. Left / right cycle the button A B X Y R L (wrap), pressing A/B/X/Y/L/R assigns it directly, exactly
;;   like the stock rows ($00:C351 CHANGE row). Like the stock rows there is no swap: a button may be given to several
;;   actions (verified on the stock rows). Default SP PREV = L (dxdefaults.asm: VULCAN Y, S.WEAPON B, SP NEXT R).
;; In flight SP NEXT (the stock CHANGE action, $00:FCBA) selects the next owned special weapon; the SP PREV button
;; selects the previous one (wrap-around, same skip rules and side effects: HUD $80:CCF9, sound $3A). Edge detected on
;; the raw pad ($9B/$9C), so a held button moves once. If the SP PREV press is handled, the stock selector is skipped
;; for that frame, so a button given to both SP PREV and SP NEXT (or SP PREV + CHANGE pressed together) moves one step
;; back, never two. Never in attract / demo ($A7 != 0).
;; Flags are in WRAM and cleared / defaulted by the game's cold-boot option init ($00:8A5D); like the stock options
;; they survive a soft reset.
;;
;; Hooks (all original bytes checked):
;;   $00:FCBA  in-flight selector entry   LDX $D4 / BMI -> JMP lr_flight
;;   $00:8A5D  cold-boot option init      SEP #$10 / LDX #$06 -> JSL lr_cold (defaults, same SEP / LDX)
;;   $00:C1ED  options init, last label   JSR $860A -> JSR lr_label (draws our labels + SP PREV too)
;;   $00:C36A  SP NEXT (CHANGE) row input LDA $9F / BIT #$04 -> JML sp_down (down now goes to SP PREV)
;;   $00:C3DB  SOUND MODE row input       -> JMP lr_sdisp (down now goes to our first row)
;;   $00:C40C  EXIT row input             -> JMP lr_xdisp (up now goes to our last row)
;;   $00:C3E5  SOUND MODE row up          JMP $C351 -> JMP sp_enter (up now goes to SP PREV)
;;   $00:C54C  "all rows normal" redraw   JSR $C47E / RTS -> JMP lr_redraw (also un-highlights our rows, draws SP PREV)
;;   $04:E54E  vulcan fire level          LDA $00FA / AND #$40 -> JSL fire_mode
;;   $01:8DBA  EXIT label VRAM address (stock table)  row 25 -> row 26
;;   $01:8E12  CONTROL PAD label "CHANGE  " -> "SP NEXT " (it selects the NEXT special weapon)
;; Free ROM: $80:FEA0-$80:FEDF, $80:FEE1-$80:FF3B and $80:FF3C-$80:FF9F (bank-0 tail fill; task code that yields via
;; $00:81DD and calls $00:8709 must live in bank 0), $8D:FD40-$8D:FFFF (bank-0D tail zero fill; the bank-0D
;; graphics DMA ends at $8D:FD3F), $84:FF40-$84:FFFF (options text, after mapcash).
;; WRAM: $7EF812-3 previous raw pad ($9B/$9C), $7EF814-5 print temps, $7EF816 rumble muted (1 = muted),
;;       $7EF817 fire mode, $7EF818 cursor row, $7EF819 highlighted row + 1 ($80 = draw all), $7EF81A draw param,
;;       $7EF81D-E SP PREV button mask (pad bit, $2000 = L). (cargoskip.asm uses $7EF810-1, $7EF81B-C.)

lorom

!PADOLD  = $7EF812          ; 16 bit
!SPPREV  = $7EF81D          ; 16 bit
!LR_T0   = $7EF814
!LR_T1   = $7EF815
!RUM_OFF = $7EF816
!FIRE    = $7EF817
!OROW    = $7EF818
!OHL     = $7EF819

if defined("RUMBLE_ROW")
    !NROWS = 4              ; FIRE MODE, RUMBLE, INF CASH, CONVOY
else
    !NROWS = 3              ; FIRE MODE, INF CASH, CONVOY
endif

macro chk(addr, b0, b1, b2)
    assert read1(<addr>) == <b0> && read1(<addr>+1) == <b1> && read1(<addr>+2) == <b2>, "lrsel: unexpected bytes at <addr>"
endmacro

;; ---- hooks
%chk($00FCBA, $A6, $D4, $30)
org $80FCBA
    jmp lr_flight

%chk($008A5D, $E2, $10, $A2)
assert read1($008A60) == $06, "lrsel: unexpected bytes at $00:8A5D"
org $808A5D
    jsl mc_cold

%chk($00C36A, $A5, $9F, $89)
assert read1($00C36D) == $04, "lrsel: unexpected bytes at $00:C36A"
org $80C36A
    jml sp_down

%chk($00C3E5, $4C, $51, $C3)
org $80C3E5
    jmp sp_enter

%chk($00C1ED, $20, $0A, $86)
org $80C1ED
    jsr mc_label0

%chk($00C3DB, $A5, $9F, $89)
org $80C3DB
    jmp lr_sdisp

%chk($00C40C, $A5, $9F, $89)
org $80C40C
    jmp lr_xdisp

%chk($00C54C, $20, $7E, $C4)
assert read1($00C54F) == $60, "lrsel: unexpected bytes at $00:C54C"
org $80C54C
    jmp lr_redraw

%chk($04E54E, $AD, $FA, $00)
assert read1($04E551) == $29 && read1($04E552) == $40, "lrsel: unexpected bytes at $04:E54E"
org $04E54E
    jsl fire_mode
    nop

;; EXIT label: stock VRAM address table ($01:8DB0 + $0A), row 25 -> 26 (room for our rows above it)
assert read2($018DBA) == $4F2E, "lrsel: unexpected EXIT address"
org $018DBA
    dw $4F4E
;; CONTROL PAD row 3 label (8 chars)
assert read1($018E12) == $43 && read1($018E13) == $48 && read1($018E19) == $20, "lrsel: unexpected CHANGE label"
org $018E12
    db "SP NEXT "

;; ---- bank 0 part 1 ($80:FEA0-$80:FEDF)
org $80FEA0
    assert read1($00FEA0) == $00 && read1($00FEBF) == $00 && read1($00FEC0) == $FF && read1($00FEDF) == $FF, "lrsel: bank 00 tail is not free at $FEA0"
lr_flight:                  ; $00:FCBA, m8 x8, D = 0 (stage task)
    jsl lr_cycle            ; C = 1: SP PREV changed the selection (HUD already updated)
    bcc +
    lda #$3A                ; the stock selector's sound; done for this frame (no second change from CHANGE)
    jmp.w $8709
+   ldx.b $D4               ; the stock selector, unchanged
    bmi +
    jmp.w $FCBE
+   rts
lr_redraw:                  ; tail of $00:C52B ("every row normal")
    jsr.w $C47E             ; EXIT, normal (the original last call)
    jsl opt_redraw          ; our highlighted row (if any), normal
    jsl sp_norm             ; SP PREV label + button, normal
    rts
lr_label:                   ; options init: the last stock label, then ours
    jsr.w $860A
    jsl lr_labelfar
    rts
lr_sdisp:                   ; SOUND MODE row input (was $00:C3DB)
    lda.b $9F
    bit #$04
    bne lr_first_j          ; down -> our first row (was EXIT)
    bit #$08
    beq +
    jmp.w sp_enter          ; up -> SP PREV row
+   jmp.w $C3E8             ; left / right (A = $9F)
lr_first_j:
    jmp lr_first
lr_p1_end:
    assert lr_p1_end <= $80FEE0, "lrsel bank-0 part 1 overflows $80:FEE0"

;; ---- bank 0 part 2 ($80:FEE1-$80:FF9F)
org $80FEE1
    assert read1($00FEE1) == $00 && read1($00FF00) == $FF && read1($00FF80) == $FF && read1($00FF9F) == $FF, "lrsel: bank 00 tail is not free at $FEE1"
lr_xdisp:                   ; EXIT row input (was $00:C40C)
    lda.b $9F
    bit #$04
    beq +
    jmp.w $C205             ; down -> GAME LEVEL row (wrap, as before)
+   bit #$08
    bne lr_last             ; up -> our last row (was SOUND MODE)
    jmp.w $C419             ; start / buttons (A = $9F)
lr_last:
    lda #!NROWS-1
    bra lr_enter
lr_first:
    lda #$00
lr_enter:                   ; A = row. Same shape as the SOUND MODE row ($00:C3CB).
    ; VRAM queue budget ($0400+$6E, 8-bit index = 256 bytes per frame): the stock rows are 9 draws of 20 bytes; ours
    ; are 10 + 16 + 10 and only the highlighted row is redrawn ($7EF819). Worst frames: $C52B + CONTROL PAD rows
    ; (180 + 16 + 2 x 20 = 236), init (labels 234 B; values 180 + 36 + 20 = 236). Re-count before adding text.
    sta.l !OROW
    jsr.w $C52B             ; every stock row in the normal colour (and ours, lr_redraw)
    jsl opt_hl              ; ours highlighted
    lda #$2F
    jsr.w $8709
.wait:
    lda #$01
    jsr.w $81DD             ; next frame
    lda.b $9F
    bit #$04
    beq +
    jsl opt_down
    bcs .exit               ; below the last row -> EXIT
    bra .snd
+   bit #$08
    beq +
    jsl opt_up
    bcs .sound              ; above the first row -> SOUND MODE
    bra .snd
+   and #$03                ; left / right: A = 1 right, 2 left
    beq .wait
    jsl mc_toggle
.snd:
    lda #$2F
    jsr.w $8709
    bra .wait
.exit:
    jmp.w $C3FC
.sound:
    jmp.w $C3CB
lr_p2_end:
    assert lr_p2_end <= $80FF3C, "lrsel bank-0 part 2 overflows $80:FF3C"

;; ---- bank 0 part 3 ($80:FF3C-$80:FF9F, tail fill; untouched in the CDL survey)
org $80FF3C
    assert read1($00FF3C) == $00 && read1($00FF5F) == $FF && read1($00FF60) == $00 && read1($00FF9F) == $FF, "lrsel: bank 00 tail is not free at $FF3C"
sp_down:                    ; SP NEXT row input (was $00:C36A LDA $9F / BIT #$04)
    lda.b $9F
    bit #$04
    bne sp_enter            ; down -> SP PREV (was SOUND MODE)
    jml $80C36E             ; the rest unchanged (BNE -> SOUND MODE)
sp_enter:                   ; SP PREV row, from SP NEXT down or SOUND MODE up
    jsr.w $C52B
    jsl sp_hl
    jmp.w sp_wait0          ; -> cursor sound, input loop
sp_wait0:
    lda #$2F
    jsr.w $8709
.loop:                      ; same shape as the CHANGE row ($00:C365)
    lda #$01
    jsr.w $81DD             ; next frame
    lda.b $9F
    bit #$04
    beq +
    jmp.w $C3CB             ; down -> SOUND MODE
+   bit #$08
    beq +
    jmp.w $C351             ; up -> SP NEXT
+   jsl sp_input            ; left / right / A B X Y L R: C = 1 if the assignment changed
    bcc .loop
    jsr.w $C52B             ; all normal
    jsl sp_hl               ; SP PREV highlighted with its new button
    bra sp_wait0
;; $80:FF80-$80:FF9F (tail fill): Y = string of the SP PREV button (16-bit load), returns m8 as called
sp_ptr:                     ; caller m8, X = button index (X high byte 0: x8 since the last sep #$10)
    rep #$30
    lda.l btn_str,x
    tay
    sep #$20                ; m8 again; X/Y stay 16 bit (sep #$10 would zero Y high: Y = $006E)
    rtl

sp_p3_end:
    assert sp_p3_end <= $80FFA0, "lrsel bank-0 part 3 overflows $80:FFA0"

;; ---- bank 0D part ($8D:FD40-$8D:FFFF, tail zero fill)
org $8DFD40
    assert read1($0DFD40) == $00 && read1($0DFFFF) == $00, "lrsel: bank 0D tail is not free at $FD40"
lr_cycle:                   ; JSL from lr_flight, m8 x8, D = 0. C = 1 if SP PREV selected another weapon.
    rep #$20
    lda.b $9B               ; raw pad: B Y .. .. .. .. .. .. | A X L R .. .. .. ..
    pha                     ; (not TAY: Y is 8 bit here, TAY/TYA would drop A/X/L/R)
    eor.l !PADOLD
    and.l !SPPREV           ; SP PREV button bits newly pressed
    beq .nopress
    pla
    sta.l !PADOLD
    and.l !SPPREV           ; still held (newly pressed)
    bne .pressed
    bra .no16
.nopress:
    pla
    sta.l !PADOLD
.no16:
    sep #$20
    bra .no
.pressed:
    sep #$20
    lda.b $A7               ; attract / demo
    bne .no
    ldx.b $D4
    bmi .no                 ; no special weapon
.prev:                      ; the $00:FCC5 walk backwards
    ldy #$0B
-   dey
    bmi .no
    dex
    bpl +
    ldx #$0A
+   lda.b $E8,x
    bmi -
    lda.b $DD,x
    beq -
    cpx.b $D4               ; = $00:FCD9 (the sound is played by lr_flight in bank 0)
    beq .no
    stx.b $D4
    jsl $80CCF9
    sec
    rtl
.no:
    clc
    rtl

lr_cold:                    ; cold-boot option init: defaults, then the replaced SEP #$10 / LDX #$06
    rep #$20
    lda.w #$2000
    sta.l !SPPREV           ; SP PREV default L
    lda.w #$0000
    sta.l !PADOLD
    sep #$20
    lda #$00
    sta.l !RUM_OFF          ; rumble default ON (the flag is "muted", so 0 = on)
    sta.l !FIRE             ; NORMAL
    sta.l !OROW
    sta.l !OHL
    sep #$10
    ldx #$06
    rtl

;; fire_mode: replaces LDA $00FA / AND #$40 at $04:E54E (vulcan "shot level"). m8 x8, D = player object.
;; Returns A = $40 (shot) or 0 with Z set accordingly, as the original. NORMAL / demo = the original instructions.
fire_mode:
    lda.l $7E00A7
    bne .stock              ; attract / demo
    lda.l !FIRE
    beq .stock
    cmp #$03
    bcs .stock
    cmp #$02
    beq .cont               ; AUTO: no button needed
    lda.l $7E00FA           ; TURBO: only while the shot button is held
    and #$40
    beq .out
.cont:
    lda.b $3B               ; hold state; 0 = the next shot is a fresh press
    beq .on
    lda.b $3D               ; hold budget left?
    bne .on
    lda #$00                ; spent: release the shot for this one frame (resets $3B), the next frame re-presses
    rtl
.on:
    lda #$40
.out:
    rtl
.stock:
    lda.l $7E00FA
    and #$40
    rtl

opt_hl:                     ; m8 x8: draw row OROW highlighted
    php
    sep #$30
    lda.l !OROW
    tax
    inc
    sta.l !OHL
    lda #$24
    jsr opt_draw
    plp
    rtl
opt_redraw:                 ; from the stock "all rows normal" redraw: our highlighted row (or all at init) normal
    php
    sep #$30
    lda.l !OHL
    beq .done
    bmi .all
    dec
    tax
    lda #$28
    jsr opt_draw
    bra .clr
.all:
    ldx #$00
-   phx
    lda #$28
    jsr opt_draw
    plx
    inx
    cpx #!NROWS
    bcc -
.clr:
    lda #$00
    sta.l !OHL
.done:
    plp
    rtl
opt_down:                   ; C = 1: below the last row
    php
    sep #$30
    lda.l !OROW
    inc
    cmp #!NROWS
    bcc opt_move
    plp
    sec
    rtl
opt_up:                     ; C = 1: above the first row
    php
    sep #$30
    lda.l !OROW
    beq .leave
    dec
    bra opt_move
.leave:
    plp
    sec
    rtl
opt_move:                   ; A = new row (php already done): old row normal, new row highlighted
    pha
    lda.l !OROW
    tax
    lda #$28
    jsr opt_draw
    pla
    sta.l !OROW
    tax
    inc
    sta.l !OHL
    lda #$24
    jsr opt_draw
    plp
    clc
    rtl
opt_toggle:                 ; A = 1 right / 2 left: change the value of row OROW and redraw it highlighted
    php
    sep #$30
    tay
    lda.l !OROW
    beq .fire
if defined("RUMBLE_ROW")
    lda.l !RUM_OFF
    eor #$01
    and #$01
    sta.l !RUM_OFF
    bra .draw
endif
.fire:
    lda.l !FIRE
    cmp #$03
    bcc +
    lda #$00
+   cpy #$02
    beq .left
    inc                     ; right: NORMAL -> TURBO -> AUTO -> NORMAL
    cmp #$03
    bcc +
    lda #$00
+   bra .store
.left:
    dec
    bpl .store
    lda #$02
.store:
    sta.l !FIRE
.draw:
    lda.l !OROW
    tax
    lda #$24
    jsr opt_draw
    plp
    rtl
opt_draw:                   ; m8 x8: A = attribute ($24 highlighted, $28 normal), X = row: that row's value text
    jml mc_draw             ; asm/mapcash.asm: INF CASH row, or the original PHB / PHK / PLB / PHA
opt_draw_cont:
    rep #$10
    cpx.w #$0000
    beq .fire
.rum:
    ldy.w #vs_rm_on
    lda.l !RUM_OFF
    and #$01
    beq .go
    ldy.w #vs_rm_off
    bra .go
.fire:
    lda.l !FIRE
    cmp #$01
    beq .f1
    bcs .f2
    ldy.w #vs_fire0
    bra .go
.f1:
    ldy.w #vs_fire1
    bra .go
.f2:
    ldy.w #vs_fire2
.go:
    pla
    jsr lr_put
    plb
    rts
lr_labelfar:                ; our labels, attribute $20 like the other labels; everything gets drawn normal next
    php
    phb
    lda #$84                ; options text bank
    pha
    plb
    rep #$10
    ldy.w #lbl_fire
    lda #$20
    jsr lr_put
if defined("RUMBLE_ROW")
    rep #$10
    ldy.w #lbl_rum
    lda #$20
    jsr lr_put
endif
    lda #$80
    sta.l !OHL
    rep #$10
    ldy.w #lbl_sp
    lda #$20
    jsr lr_put
    plb
    plp
    rtl

;; ---- SP PREV row (CONTROL PAD row 4)
sp_hl:                      ; draw the SP PREV row highlighted
    php
    sep #$30
    lda #$24
    bra sp_draw
sp_norm:                    ; draw the SP PREV row normal (from the stock "all rows normal" redraw)
    php
    sep #$30
    lda #$28
sp_draw:                    ; m8 x8: A = attribute ($24 highlighted, $28 normal)
    phb
    pha
    lda #$84                ; options text bank
    pha
    plb
    lda 1,s                 ; restore attribute for the SP PREV label
    rep #$10
    ldy.w #lbl_sp
    jsr lr_put
    jsr sp_index            ; X = button index 0..10
    jsl sp_ptr              ; Y = button string (16-bit load; an 8-bit A would keep its high byte $20 -> Y = $206E,
                            ; a zero-length queue entry = 65536-byte DMA, NMI never ends)
    pla
    jsr lr_put
    ; lr_put returns with 8-bit X/Y
    plb
    plp
    rtl
sp_index:                   ; -> X = index (0 A, 2 B, 4 X, 6 Y, 8 R, 10 L) of the SP PREV mask; 10 (L) if unknown. m8
    rep #$20
    lda.l !SPPREV
    ldx #$0A
-   cmp.l $818E62,x         ; stock table: pad mask of button index X
    beq +
    dex
    dex
    bpl -
    ldx #$0A
+   sep #$20
    rts
sp_input:                   ; m8 x8: C = 1 if left / right / a button press changed SP PREV (same mapping as $00:C377)
    php
    sep #$30
    lda.b $9F
    bit #$01
    bne .right
    bit #$02
    bne .left
    ldx #$06                ; Y
    bit #$40
    bne .set
    ldx #$02                ; B
    bit #$80
    bne .set
    lda.b $A0
    ldx #$04                ; X
    bit #$40
    bne .set
    ldx #$00                ; A
    bit #$80
    bne .set
    ldx #$08                ; R
    bit #$10
    bne .set
    ldx #$0A                ; L
    bit #$20
    bne .set
    plp
    clc
    rtl
.right:
    jsr sp_index
    inx
    inx
    cpx #$0C
    bne .set
    ldx #$00
    bra .set
.left:
    jsr sp_index
    dex
    dex
    bpl .set
    ldx #$0A
.set:
    rep #$20
    lda.l $818E62,x
    sta.l !SPPREV
    sep #$20
    plp
    sec
    rtl
lr_put:                     ; m8 x16, DB = $84 (options text), Y = string [vram lo, vram hi, count, chars], A = attribute.
    sta.l !LR_T0            ; Appends one entry to the VRAM queue at $0400 + $6E, as $00:860A does.
    rep #$20                ; X = $6E (8-bit index) without touching Y
    lda.b $6E
    and.w #$00FF
    tax
    sep #$20
    lda #$80
    sta.l $7E0400,x
    inx
    lda.w $0000,y
    sta.l $7E0400,x
    inx
    iny
    lda.w $0000,y
    sta.l $7E0400,x
    inx
    iny
    lda.w $0000,y
    sta.l !LR_T1
    asl
    sta.l $7E0400,x
    inx
    iny
-   lda.w $0000,y
    sta.l $7E0400,x
    inx
    iny
    lda.l !LR_T0
    sta.l $7E0400,x
    inx
    lda.l !LR_T1
    dec
    sta.l !LR_T1
    bne -
    sep #$10
    stx.b $6E
    rts

lr_far_end:
    assert lr_far_end <= $8E0000, "lrsel code overflows bank 0D"
print "lrsel: $80:FEA0-", hex(lr_p1_end), " $80:FEE1-", hex(lr_p2_end), " $80:FF3C-", hex(sp_p3_end), " $8D:FD40-", hex(lr_far_end)

;; text tilemap $4C00 (32 x 32, ASCII font, the font has no "/"): SOUND MODE is row 18 col 10, its value row 20 col 12.
;; Ours: label col 8, value col 19, rows 22 (FIRE MODE), 23 (RUMBLE). EXIT row 26 col 14.
;; SP PREV: CONTROL PAD rows VULCAN 13, S.WEAPON 14, SP NEXT 15 (labels col 10-12, buttons col 20); ours row 16.
;; Text lives after mapcash in the bank-04 tail fill. Do not use $0D:EE40-$0D:FD3F:
;; those bytes (including zero fill) are DMA'd into sprite VRAM.
org $84FF95             ; moved up: mapcash (CONVOY strings) now uses $84:FF40-$84:FF94
    assert read4($04FF40) == $FFFFFFFF && read4($04FF60) == $00000000 && read4($04FF80) == $FFFFFFFF && read4($04FFA0) == $00000000 && read4($04FFC0) == $FFFFFFFF, "lrsel: bank 04 options text area is not free"
lbl_fire:
    dw $4EC8 : db 9 : db "FIRE MODE"
lbl_rum:
    dw $4EE8 : db 6 : db "RUMBLE"
vs_fire0:
    dw $4ED3 : db 6 : db "NORMAL"
vs_fire1:
    dw $4ED3 : db 6 : db "TURBO "
vs_fire2:
    dw $4ED3 : db 6 : db "AUTO  "
vs_rm_on:
    dw $4EF3 : db 3 : db "ON "
vs_rm_off:
    dw $4EF3 : db 3 : db "OFF"
lbl_sp:
    dw $4E0C : db 8 : db "SP PREV "
btn_a:
    dw $4E14 : db 1 : db "A"
btn_b:
    dw $4E14 : db 1 : db "B"
btn_x:
    dw $4E14 : db 1 : db "X"
btn_y:
    dw $4E14 : db 1 : db "Y"
btn_r:
    dw $4E14 : db 1 : db "R"
btn_l:
    dw $4E14 : db 1 : db "L"
btn_str:
    dw btn_a, btn_b, btn_x, btn_y, btn_r, btn_l
sp_text_end:
    assert sp_text_end <= $850000, "lrsel options text overflows bank 04"
incsrc "mapcash.asm"
