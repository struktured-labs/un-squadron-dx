;; U.N. Squadron DX - mid-game INF CASH option and overworld quick convoy destroy.
;; Included by asm/lrsel.asm, so every DX options build (with or without rumble) has both features.
;;
;; INF CASH: $7EF81F = 0 ON (default), 1 OFF. Once main slots 0, 1, 2, 6 are cleared (bit $02 clear, as $00:B1ED)
;; and threats 7, 8, 9 are gone ($0F24+x = 0, as $00:B213), money $D7-$D9 (BCD, units of $100) is topped up to
;; $09 99 99 = $9,999,900, the largest value the shop ($00:BA1F) and HUD ($00:CC05) display.
;; Map convoy: hold SELECT 60 game frames on a selectable slot 10-13 -> award the stock stage-$09 clear bonus
;; ($81:9B79 + 18 = BCD $0200 = $20,000) and run the stock post-clear map transition $00:B1CE.
;; Free ROM: $84:FCD0-$84:FFFF (bank-04 tail fill), bank-0 trampolines $80:FE80-$80:FE9F.

!CASH_OFF = $7EF81F
!MC_CNT   = $7EF820         ; frames Select held; $FF = triggered, wait for release
!MC_SLOT  = $7EF821
!MC_SND   = $7EF822         ; explosion sound pending until the map is rebuilt
!MC_HOLD  = 60
if defined("RUMBLE_ROW")
    !CASHROW = 2
    !CASHVRAM = $4F00       ; row 24, under RUMBLE (row 23)
else
    !CASHROW = 1
    !CASHVRAM = $4EE0       ; row 23, under FIRE MODE (row 22)
endif

;; ---- hooks (lrsel.asm already redirected the options calls to the routines below)
assert read3($00B239) == $86D820, "mapcash: unexpected bytes at $00:B239"
org $80B239
    jsr mc_map0             ; common entry of every world-map build
assert read4($00B309) == $9FA52064, "mapcash: unexpected bytes at $00:B309"
org $80B309
    jml mc_loop             ; was STZ $20 / LDA $9F
assert read4($00BA1F) == $2485D9A5, "mapcash: unexpected bytes at $00:BA1F"
org $80BA1F
    jml mc_shop             ; shop entry, purchase and sale all refresh the money display here
assert read3($00C540) == $C45920, "mapcash: unexpected bytes at $00:C540"
org $80C540
    jsr mc_split

org $80FE80
    assert read4($00FE80) == $FFFFFFFF && read4($00FE9C) == $FFFFFFFF, "mapcash: bank 00 $FE80 is not free"
mc_split:                   ; split the OPTION MODE redraw-all across two frames (VRAM queue is 256 bytes)
    lda #$01
    jsr.w $81DD
    jmp.w $C459
mc_label0:                  ; options init: flush the stock labels, then draw ours
    jsr.w $860A
    lda #$01
    jsr.w $81DD
    jsl mc_labels
    rts
mc_map0:
    jsl mc_map
    jmp.w $86D8
mc_fade:                    ; stock fade-out to forced blank ($76 = $80); must run in bank 0 because it yields via $81DD
    jsr.w $853C
    rtl
mc_b0_end:
    assert mc_b0_end <= $80FEA0, "mapcash bank-0 trampolines overflow"

org $84FCD0
    assert read4($04FCD0) == $FFFFFFFF && read4($04FFFC) == $00000000, "mapcash: bank 04 tail is not free"

macro mc_call(target)
    phk
    pea.w ?ret-1
    jml <target>
?ret:
endmacro

mc_cold:
    %mc_call(lr_cold)
    php
    sep #$20
    lda #$00
    sta.l !CASH_OFF
    sta.l !MC_CNT
    sta.l !MC_SLOT
    sta.l !MC_SND
    plp
    rtl

;; ---- money
mc_cash:                    ; m8 x8, D = 0; preserves X and Y
    lda.l !CASH_OFF
    ora.b $A7
    bne .no
    lda.l $7E0F24
    beq .no
    and #$02
    bne .no
    lda.l $7E0F25
    beq .no
    and #$02
    bne .no
    lda.l $7E0F26
    beq .no
    and #$02
    bne .no
    lda.l $7E0F2A
    beq .no
    and #$02
    bne .no
    lda.l $7E0F2B
    ora.l $7E0F2C
    ora.l $7E0F2D
    bne .no
    lda #$99
    sta.b $D7
    sta.b $D8
    lda #$09
    sta.b $D9
.no:
    rts

mc_shop:
    php
    sep #$30
    jsr mc_cash
    plp
    lda.b $D9
    sta.b $24
    jml $80BA23

mc_map:
    php
    sep #$30
    jsr mc_cash
    lda #$00
    sta.l !MC_CNT
    lda.b $98               ; a Select still held on entering the map must be released first
    and #$20
    beq +
    lda #$FF
    sta.l !MC_CNT
+   lda.l !MC_SND
    beq +
    lda #$00
    sta.l !MC_SND
    ldx.b $72               ; same sound queue as $00:8709
    lda #$43                ; stock cargo explosion ($04:FCBA)
    sta.l $7E0BE0,x
    lda #$00
    sta.l $7E0BE1,x
    txa
    inc
    inc
    and #$7F
    sta.b $72
+   plp
    rtl

;; ---- map input loop, once per game frame
mc_loop:
    php
    sep #$30
    phx
    phy
    jsr mc_cash
    lda.b $98
    and #$30                ; Select = $20, Start = $10
    cmp #$20
    bne .reset
    lda.b $A7
    bne .reset
    lda.l $7E0F1E
    tax
    cpx #$0A
    bcc .reset
    cpx #$0E
    bcs .reset
    lda.l $81836F,x
    cmp #$09
    bne .reset
    lda.l $7E0F24,x         ; same selectability test as $00:B339
    beq .reset
    and #$F0
    bne .reset
    lda.l !MC_CNT
    cmp #$FF
    beq .done
    txa
    cmp.l !MC_SLOT
    beq +
    sta.l !MC_SLOT
    lda #$00
    sta.l !MC_CNT
+   lda.l !MC_CNT
    inc
    sta.l !MC_CNT
    cmp #!MC_HOLD
    bcc .done
    lda #$FF
    sta.l !MC_CNT
    jsr mc_pay
    lda #$01
    sta.l !MC_SND
    jsl mc_fade             ; $00:B239 queues the BG3 font reload ($86D8: $1100 bytes to VRAM $4000) before the
                            ; fade in $BB65; the stock callers reach $B224 only after fading out, so fade first
    ply
    plx
    plp
    jml $80B1CE             ; stock clear: $0F6A,x = $FF, rebuild map, respawn truck, move threats
.reset:
    lda #$00
    sta.l !MC_CNT
.done:
    ply
    plx
    plp
    stz.b $20
    lda.b $9F
    jml $80B30D

mc_pay:                     ; exact stage-$09 clear bonus, capped at the maximum displayable money
    lda.b $D9
    pha
    sed
    clc
    lda.b $D7
    adc.l $819B8B
    sta.b $D7
    lda.b $D8
    adc.l $819B8C
    sta.b $D8
    lda.b $D9
    adc #$00
    sta.b $D9
    cld
    bcs .internal
    pla
    cmp #$10
    bcs .done               ; already above the display cap: keep the stock internal value
    lda.b $D9
    cmp #$10
    bcc .done
    lda #$99
    sta.b $D7
    sta.b $D8
    lda #$09
    sta.b $D9
    rts
.internal:
    pla
    lda #$99
    sta.b $D7
    sta.b $D8
    sta.b $D9
.done:
    rts

;; ---- OPTION MODE
mc_toggle:                  ; A = 1 right / 2 left
    pha
    php
    sep #$20
    lda.l !OROW
    cmp #!CASHROW
    beq .cash
    plp
    pla
    jml opt_toggle
.cash:
    lda.l !CASH_OFF
    eor #$01
    and #$01
    sta.l !CASH_OFF
    plp
    pla
    ; redraw highlighted through the stock opt_hl
    jml opt_hl

mc_draw:                    ; replaces the start of opt_draw (JSR in bank $8D): A = attribute, X = row
    cpx #!CASHROW
    beq .cash
    phb
    pha
    lda #$84                ; options text bank
    pha
    plb
    pla
    pha
    jml opt_draw_cont
.cash:
    sta.l !LR_T0
    rep #$10
    ldy.w #mc_vs_on
    lda.l !CASH_OFF
    and #$01
    beq +
    ldy.w #mc_vs_off
+   jsr mc_put
    ; return to the JSR caller in bank $8D
    rep #$20
    pla
    sta.l !LR_T0
    sep #$20
    lda #$8D
    pha
    rep #$20
    lda.l !LR_T0
    pha
    sep #$30
    rtl

mc_labels:
    %mc_call(lr_labelfar)
    php
    sep #$20
    lda #$20
    sta.l !LR_T0
    rep #$10
    ldy.w #mc_lbl
    jsr mc_put
    plp
    rtl

mc_put:                     ; m8 x16, Y = string in this bank [vram lo, vram hi, count, chars]; attribute in !LR_T0
    phb
    phk
    plb
    rep #$20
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
    plb
    rts

mc_lbl:
    dw !CASHVRAM+8 : db 8 : db "INF CASH"
mc_vs_on:
    dw !CASHVRAM+19 : db 3 : db "ON "
mc_vs_off:
    dw !CASHVRAM+19 : db 3 : db "OFF"
mc_end:
    assert mc_end <= $84FF40, "mapcash code overlaps options text at $84:FF40"
print "mapcash: $80:FE80-", hex(mc_b0_end), " $84:FCD0-", hex(mc_end)
