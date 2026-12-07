;; U.N. Squadron DX - L/R special-weapon cycling, switchable on the OPTION MODE ("MAINTENANCE") screen.
;; Assemble with asar onto the FastROM ROM (after rumble.asm / opt.asm / cargoskip.asm if used; all touch disjoint bytes).
;;
;; Stock selection (documented in README):
;;   * Special weapons are bought in the shop before a mission; the owned list is $E8-$F2 (weapon id, $FF = empty
;;     slot) with ammo $DD-$E7; $D4 = selected slot ($80+ = none).
;;   * In flight the CHANGE button (OPTION MODE, CONTROL PAD; default X, any of A/B/X/Y/L/R) selects the NEXT slot:
;;     $00:FCBA, called every game frame by the stage task loop $00:C725 (also while paused), on a CHANGE press
;;     ($FC bit 5) walks forward over the 11 slots with wrap-around, skipping empty ids ($E8,x bit 7) and empty ammo
;;     ($DD,x = 0); if the slot found differs from $D4: STX $D4, JSL $80:CCF9 (HUD weapon name/icon), sound $3A.
;;   * L and R do nothing in flight unless the player assigned one of them to VULCAN, S.WEAPON or CHANGE.
;;
;; This patch: OPTION MODE gets a row "LR CHANGE" (value ON / OFF) between SOUND MODE and EXIT (up/down to reach it,
;; left/right toggles, cursor sound $2F). Default OFF: the flag is cleared by the game's cold-boot option init
;; ($00:8A5D) and, like the stock options, survives a soft reset.
;; When ON, in flight: R = next owned special weapon, L = previous, wrap-around, same skip rules and the same side
;; effects as the stock selector ($D4, JSL $80:CCF9, sound $3A). A shoulder button the player assigned to
;; VULCAN / S.WEAPON / CHANGE keeps only that stock role. Never in attract / demo ($A7 != 0).
;; When OFF, the in-flight code only records the L/R state (private WRAM) and runs the stock selector unchanged.
;;
;; Hooks (all original bytes checked):
;;   $00:FCBA  in-flight selector entry   LDX $D4 / BMI -> JMP lr_flight
;;   $00:8A5D  cold-boot option init      SEP #$10 / LDX #$06 -> JSL lr_cold (clears the flag, same SEP / LDX)
;;   $00:C1ED  options init, last label   JSR $860A -> JSR lr_label (draws "LR CHANGE" too)
;;   $00:C3DB  SOUND MODE row input       -> JMP lr_sdisp (down now goes to the new row)
;;   $00:C40C  EXIT row input             -> JMP lr_xdisp (up now goes to the new row)
;;   $00:C54C  "all rows normal" redraw   JSR $C47E / RTS -> JMP lr_redraw (also redraws the new value)
;; Free ROM: $80:FEA0-$80:FEDF and $80:FEE1-$80:FF9F (bank-0 tail fill; task code that yields via $00:81DD and
;; calls $00:8709 must live in bank 0), $8D:FE00-$8D:FFFF (bank-0D tail zero fill; never read in any surveyed run).
;; WRAM: $7EF812 flag (1 = on), $7EF813 previous L/R state, $7EF814-$7EF815 print temps.

lorom

!LR_ON   = $7EF812
!LR_PREV = $7EF813
!LR_T0   = $7EF814
!LR_T1   = $7EF815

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
    jsl lr_cold

%chk($00C1ED, $20, $0A, $86)
org $80C1ED
    jsr lr_label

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

;; ---- bank 0 part 1 ($80:FEA0-$80:FEDF)
org $80FEA0
    assert read1($00FEA0) == $00 && read1($00FEBF) == $00 && read1($00FEC0) == $FF && read1($00FEDF) == $FF, "lrsel: bank 00 tail is not free at $FEA0"
lr_flight:                  ; $00:FCBA, m8 x8, D = 0 (stage task)
    jsl lr_cycle            ; C = 1: L/R changed the selection (HUD already updated)
    bcc +
    lda #$3A                ; the stock selector's sound; done for this frame (no second change from CHANGE)
    jmp.w $8709
+   ldx.b $D4               ; the stock selector, unchanged
    bmi +
    jmp.w $FCBE
+   rts
lr_redraw:                  ; tail of $00:C52B ("every row normal")
    jsr.w $C47E             ; EXIT, normal (the original last call)
    lda #$28
    jsl lr_value            ; ours, normal
    rts
lr_label:                   ; options init: the last stock label, then ours
    jsr.w $860A
    jsl lr_labelfar
    rts
lr_sdisp:                   ; SOUND MODE row input (was $00:C3DB)
    lda.b $9F
    bit #$04
    bne lr_row_j            ; down -> LR CHANGE row (was EXIT)
    bit #$08
    beq +
    jmp.w $C351             ; up -> CHANGE row
+   jmp.w $C3E8             ; left / right (A = $9F)
lr_row_j:
    jmp lr_row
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
    bne lr_row              ; up -> LR CHANGE row (was SOUND MODE)
    jmp.w $C419             ; start / buttons (A = $9F)
lr_row:                     ; the new row, same shape as the SOUND MODE row ($00:C3CB)
    ; VRAM queue budget ($0400+$6E, 8-bit index = 256 bytes per frame): each value draw is 20 bytes. $C52B now
    ; issues 10 (200 B); the worst frame (CONTROL PAD rows: $C52B + 2 draws) is 240 B, the init frame 196 B.
    ; Do not add more text to this screen without re-counting.
    jsr.w $C52B             ; every row in the normal colour (ours included, lr_redraw)
    lda #$24
    jsl lr_value            ; ours highlighted
    lda #$2F
    jsr.w $8709
.wait:
    lda #$01
    jsr.w $81DD             ; next frame
    lda.b $9F
    bit #$04
    beq +
    jmp.w $C3FC             ; down -> EXIT
+   bit #$08
    beq +
    jmp.w $C3CB             ; up -> SOUND MODE
+   and #$03                ; left / right: toggle
    beq .wait
    lda.l !LR_ON
    eor #$01
    and #$01                ; only 0 / 1 are ever stored
    sta.l !LR_ON
    lda #$24
    jsl lr_value
    lda #$2F
    jsr.w $8709
    bra .wait
lr_p2_end:
    assert lr_p2_end <= $80FFA0, "lrsel bank-0 part 2 overflows $80:FFA0"

;; ---- bank 0D part ($8D:FE00-$8D:FFFF, tail zero fill)
org $8DFE00
    assert read1($0DFE00) == $00 && read1($0DFFFF) == $00, "lrsel: bank 0D tail is not free at $FE00"
lr_cycle:                   ; JSL from lr_flight, m8 x8, D = 0. C = 1 if L/R selected another weapon.
    lda.b $9C               ; A X L R ---- : L = $20, R = $10
    and #$30
    tay                     ; Y = current L/R
    eor.l !LR_PREV
    and.b $9C               ; new presses only
    and #$30
    sta.l !LR_T0
    tya
    sta.l !LR_PREV
    lda.l !LR_ON
    and #$01
    beq .no
    lda.b $A7               ; attract / demo
    bne .no
    ldx.b $D4
    bmi .no                 ; no special weapon
    lda.l $7EFFD8           ; buttons the player gave to VULCAN / S.WEAPON / CHANGE keep only that role
    ora.l $7EFFDA
    ora.l $7EFFDC
    eor #$FF
    and.l !LR_T0
    bit #$10
    bne .next
    bit #$20
    bne .prev
.no:
    clc
    rtl
.next:                      ; = $00:FCC5
    ldy #$0B
-   dey
    bmi .no
    inx
    cpx #$0B
    bcc +
    ldx #$00
+   lda.b $E8,x
    bmi -
    lda.b $DD,x
    beq -
    bra .set
.prev:                      ; the same walk backwards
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
.set:                       ; = $00:FCD9 (the sound is played by lr_flight in bank 0)
    cpx.b $D4
    beq .no
    stx.b $D4
    jsl $80CCF9
    sec
    rtl
lr_cold:                    ; cold-boot option init: flag off, then the replaced SEP #$10 / LDX #$06
    lda #$00
    sta.l !LR_ON
    sep #$10
    ldx #$06
    rtl
lr_labelfar:                ; "LR CHANGE" label, attribute $20 like the other labels
    php
    phb
    phk
    plb
    rep #$10
    ldy.w #lr_s_label
    lda #$20
    jsr lr_put
    plb
    plp
    rtl
lr_value:                   ; A = attribute ($24 highlighted, $28 normal): "ON" / "OFF" under the label
    php
    phb
    phk
    plb
    rep #$10
    pha
    ldy.w #lr_s_off
    lda.l !LR_ON
    and #$01
    beq +
    ldy.w #lr_s_on
+   pla
    jsr lr_put
    plb
    plp
    rtl
lr_put:                     ; m8 x16, DB = this bank, Y = string [vram lo, vram hi, count, chars], A = attribute.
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
;; text tilemap $4C00 (32 x 32, ASCII font): SOUND MODE is row 18 col 10, its value row 20 col 12, EXIT row 25.
lr_s_label:
    dw $4ECA : db 9 : db "LR CHANGE"     ; $4C00 + row 22 * 32 + col 10 (the font has no "/")
lr_s_on:
    dw $4EEC : db 8 : db "   ON   "     ; $4C00 + row 23 * 32 + col 12
lr_s_off:
    dw $4EEC : db 8 : db "  OFF   "
lr_far_end:
    assert lr_far_end <= $8E0000, "lrsel code overflows bank 0D"
print "lrsel: $80:FEA0-", hex(lr_p1_end), " $80:FEE1-", hex(lr_p2_end), " $8D:FE00-", hex(lr_far_end)
