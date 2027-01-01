;; U.N. Squadron DX - convoy (cargo) mission skip. Assemble with asar onto the FastROM ROM (after rumble.asm / opt.asm
;; if those are used; the three files touch disjoint bytes). Refs issue #1.
;;
;; The mission: map nodes 10-13 (green supply trucks) play stage $AF = $09. A controller object in slot $14C0
;; (handler $84:C64A) counts a BCD clock down from 43.00 s ($14F3 seconds, $14F2 hundredths, $14F1 fraction;
;; -0.0166 s per game frame) while three cargo objects (handler $84:C764, HP $18) cross the screen late in the stage.
;; $14F0 = cargo left (3).
;;   * last cargo destroyed ($84:C795 DEC $14F0 -> 0): STZ $14C0 (controller gone, clock frozen at the time left),
;;     task $00:CFAE started in task slot 0 (JSL $80:81BD), $AB = $88. $B2 stays 0.
;;   * clock runs out ($84:C666): $AB = $B2 = $88, clock zeroed, same task.
;; The results task ($00:CFD8, common to all stages) awards the stage bonus from tables $81:9B63 (points) and
;; $81:9B79 (money), indexed by $AF, when $B2 == 0 - stage $09: BCD $0050 / $0200, shown as 5000 points / $20000 - or shows NO BONUS when
;; $B2 != 0; then it refunds unused special-weapon ammo. Nothing reads the clock after the mission ends: the time
;; left is not part of the reward. Destroying a cargo object gives no points or money of its own.
;;
;; Skip (DX): hold SELECT for !CARGO_HOLD_FRAMES (120 = 2 s) game frames during unpaused flight in the convoy mission.
;; The mission then ends exactly as if the last cargo had just been destroyed: every remaining cargo object becomes the
;; same explosion the kill path makes ($84:C784, without its counter decrement), $14F0 = 0, controller removed (the
;; clock freezes at the time left, as on a real clear), task $00:CFAE, $AB = $88, $B2 untouched -> full bonus.
;; Start is the normal pause / unpause again (this patch does not touch it); Select does nothing while paused.
;; Select is free: the stock game never uses it in flight ($00:E16D masks the pad with $1F before building the logical
;; input; only a Select+Start soft reset exists, disabled by $01:A2FC = 0), the options screens and the DX LR / fire
;; mode features do not read it either.
;; While Select is held an indicator is drawn on the BG text layer (VRAM queue, like the options text): "SKIP ........"
;; at row 10 col 9 (under the mission clock), one cell turns to "O" every 15 frames; releasing early (or the skip, or
;; the end of the stage) blanks it. Nothing is drawn when Select is not held, so there is no cost otherwise.
;; Never active: other stages ($AF != $09), attract / demo ($A7 != 0), stage ending ($AA / $AB != 0), paused,
;; clock gone (slot $14C0 not the controller). The shop and menus never run this code (stage task only).
;;
;; Hook: $00:E03D (stage pause toggle, called every game frame by the stage task loop $00:C725, also while paused)
;;   -> JMP cs_pause ($80:FE70, bank-0 tail fill)
;;   -> JSL cs_hold ($8B:FF00, bank-0B tail zero fill); the indicator code is at $88:FEE0 (bank-08 tail zero fill).
;; WRAM: $7EF810 hold counter, $7EF811 indicator state (0 = none, n + 1 = n cells filled), $7EF81B scratch
;;       (rumble.asm uses $7EF800-$7EF80E, lrsel.asm $7EF812-$7EF81A; the game never writes $7EF200-$7EFFCF).

lorom

!CARGO_HOLD_FRAMES = 120    ; game frames (60 Hz) Select must stay held in flight: 120 = 2 s. Range 16..255.
!CS_CNT = $7EF810
!CS_UI  = $7EF811
!CS_T0  = $7EF81B
!CS_T1  = $7EF81C
assert !CARGO_HOLD_FRAMES >= 16 && !CARGO_HOLD_FRAMES <= 255, "!CARGO_HOLD_FRAMES must be 16..255"

assert read1($00E03D) == $A5 && read1($00E03E) == $AA && read1($00E03F) == $D0 && read1($00E040) == $1F, "unexpected bytes at $00:E03D"
org $80E03D
    jmp cs_pause            ; was LDA $AA / BNE $E060 (the byte at $E040 is now unused)

org $80FE70
    assert read1($00FE70) == $00 && read1($00FE7F) == $00 && read1($00FE80) == $FF && read1($00FE9F) == $FF, "bank 00 tail is not free at $FE70"
cs_pause:                   ; m8 x8, D = 0, DB = $81 (stage task)
    jsr .orig
    jsl cs_hold
    rts
.orig:                      ; the original routine: LDA $AA / BNE (rts) / ... continues at $E041
    lda.b $AA
    bne .ret
    jmp.w $E041
.ret:
    rts
cs_pause_end:
    assert cs_pause_end <= $80FEA0, "cargoskip bank-0 code overflows $80:FEA0"

org $8BFF00
    assert read1($0BFF00) == $00 && read1($0BFFFF) == $00, "bank 0B tail is not free at $FF00"
cs_hold:                    ; m8 x8, D = 0
    lda.b $A9               ; paused: Start is a normal pause, Select does nothing
    bne .clear
    lda.b $98               ; SELECT held (pad 1 high byte, read in the NMI: B Y Sel Start U D L R)
    and #$20
    beq .clear
    lda.b $AF
    cmp #$09                ; convoy mission only
    bne .clear
    lda.b $A7               ; attract / demo
    ora.b $AA
    ora.b $AB               ; stage already ending
    bne .clear
    lda.l $7E14C0           ; the clock controller must still be running
    bpl .clear
    lda.l $7E14C1
    cmp #$4A
    bne .clear
    lda.l $7E14C2
    cmp #$C6
    bne .clear
    lda.l !CS_CNT
    inc
    sta.l !CS_CNT
    cmp #!CARGO_HOLD_FRAMES
    bcs .skip
    jsl cs_ui_update        ; A = frames held (1 .. HOLD-1)
    rtl
.clear:
    lda.l !CS_UI
    beq +
    jsl cs_ui_clear         ; blank the indicator (if it was drawn)
+   lda #$00
    sta.l !CS_CNT
    rtl
.skip:
    lda #$00
    sta.l !CS_CNT
    jsl cs_ui_clear
    ; falls into the shared skip action (also used by the CONVOY = SKIP option)
cs_skip_body:               ; entered by JSL from cv_do_skip (asm/convoy.asm, by address); ends the mission exactly as the last cargo kill does
    rep #$10
    ldx.w #$0FC0            ; every live cargo object -> explosion (= $84:C784 without DEC $14F0)
.obj:
    lda.l $7E0000,x
    bpl .next
    lda.l $7E0001,x
    cmp #$64
    bne .next
    lda.l $7E0002,x
    cmp #$C7
    bne .next
    lda.l $7E0003,x
    and #$7F
    cmp #$04
    bne .next
    lda #$C0
    sta.l $7E0000,x
    lda #$88
    sta.l $7E0001,x
    lda #$FC
    sta.l $7E0002,x
    lda #$04
    sta.l $7E0003,x
.next:
    rep #$21
    txa
    adc.w #$0040
    tax
    sep #$20
    cpx.w #$2000
    bne .obj
    sep #$10
    lda #$00
    sta.l $7E14F0           ; no cargo left
    sta.l $7E14C0           ; controller gone: clock frozen at the time left
    rep #$20
    lda.w #$CFAE            ; mission-end task, as $84:C79E / $84:C679 start it
    ldx #$00
    jsl $8081BD
    sep #$20
    lda #$88
    sta.b $AB
    rtl
cs_hold_end:
    assert cs_hold_end <= $8C0000, "cargoskip code overflows bank 0B"
;; ---- skip indicator (bank 08 tail zero fill). VRAM queue entries are appended at $0400 + $6E as $00:860A does; only
;; written while the index is below $C0 / $D8 so the frame's other text can never overflow the 256-byte queue.
org $88FEE0
    assert read1($08FEE0) == $00 && read1($08FFFF) == $00, "bank 08 tail is not free at $FEE0"
!CS_VRAM = $4D49            ; row 10, col 9 of the text tilemap ($4C00 + 10 * 32 + 9)
cs_ui_update:               ; JSL, m8 x8, D = 0. A = frames held (1 .. HOLD-1)
    php
    phb
    phk
    plb
    sep #$30
    ldx #$00
-   cmp #15                 ; X = cells that should be filled = frames / 15
    bcc +
    sbc #15
    inx
    bra -
+   lda.l !CS_UI
    bne .have
    lda.b $6E
    cmp #$C0
    bcs .out
    phx
    rep #$10
    ldy.w #cs_s_full
    jsr cs_put
    plx
    lda #$01
    sta.l !CS_UI
    bra .out
.have:
    dec                     ; cells drawn
    tay
    txa
    sta.l !CS_T0
    tya
    cmp.l !CS_T0
    bcs .out                ; nothing new
    ldx.b $6E
    cpx #$E0
    bcs .out
    lda #$80
    sta.l $7E0400,x
    inx
    tya
    clc
    adc.b #(!CS_VRAM+5)&$FF
    sta.l $7E0400,x
    inx
    lda.b #(!CS_VRAM+5)>>8
    sta.l $7E0400,x
    inx
    lda #$02
    sta.l $7E0400,x
    inx
    lda #$4F                ; "O"
    sta.l $7E0400,x
    inx
    lda #$20
    sta.l $7E0400,x
    inx
    stx.b $6E
    lda.l !CS_UI
    inc
    sta.l !CS_UI
.out:
    plb
    plp
    rtl
cs_ui_clear:                ; JSL, m8 x8, D = 0: blank the indicator if it is up (retried each frame if the queue is full)
    php
    phb
    phk
    plb
    sep #$30
    lda.l !CS_UI
    beq .out
    lda.b $AF
    cmp #$09
    bne .zero               ; another stage / screen: nothing of ours is on it, just forget
    lda.b $6E
    cmp #$D8
    bcs .out
    rep #$10
    ldy.w #cs_s_blank
    jsr cs_put
.zero:
    lda #$00
    sta.l !CS_UI
.out:
    plb
    plp
    rtl
cs_put:                     ; m8 x16, DB = this bank, Y = string [vram lo, vram hi, count, chars], attribute $20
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
    sta.l !CS_T1
    asl
    sta.l $7E0400,x
    inx
    iny
-   lda.w $0000,y
    sta.l $7E0400,x
    inx
    iny
    lda #$20
    sta.l $7E0400,x
    inx
    lda.l !CS_T1
    dec
    sta.l !CS_T1
    bne -
    sep #$10
    stx.b $6E
    rts
cs_s_full:
    dw !CS_VRAM : db 13 : db "SKIP ........"
cs_s_blank:
    dw !CS_VRAM : db 13 : db "             "
cs_ui_end:
    assert cs_ui_end <= $890000, "cargoskip indicator overflows bank 08"
print "cargoskip: $80:FE70-", hex(cs_pause_end), " $8B:FF00-", hex(cs_hold_end), " $88:FEE0-", hex(cs_ui_end), " hold ", dec(!CARGO_HOLD_FRAMES), " frames"
print "cargoskip skip body: ", hex(cs_skip_body)
