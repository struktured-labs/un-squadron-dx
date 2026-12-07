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
;; Skip: press Start in the mission - the game pauses as always - and KEEP it held. After !CARGO_HOLD_FRAMES game
;; frames of continuous hold while paused, the game unpauses (same sounds as a normal unpause) and the mission ends
;; exactly as if the last cargo had just been destroyed: every remaining cargo object becomes the same explosion the
;; kill path makes ($84:C784, without its counter decrement), $14F0 = 0, controller removed (the clock freezes at the
;; time left, as on a real clear - the clock is stopped while paused, so this is the time left when Start went down),
;; task $00:CFAE, $AB = $88, $B2 untouched -> full bonus.
;; A tap still pauses / unpauses: the counter only runs while paused AND Start is held, and is cleared otherwise.
;; Pressing Start while paused unpauses (that press is an edge), so holding it then does nothing.
;; Never active: other stages ($AF != $09), attract / demo ($A7 != 0), stage ending ($AA / $AB != 0), clock gone
;; (slot $14C0 not the controller). The shop and menus never run this code (stage task only).
;;
;; Hook: $00:E03D (stage pause toggle, called every game frame by the stage task loop $00:C725, also while paused)
;;   -> JMP cs_pause ($80:FE70, bank-0 tail fill; needed because the sound call $00:8709 is a JSR routine)
;;   -> JSL cs_hold ($8B:FF00, bank-0B tail zero fill).
;; WRAM: $7EF810 hold counter (rumble.asm uses $7EF800-$7EF80E; the game never writes $7EF200-$7EFFCF).

lorom

!CARGO_HOLD_FRAMES = 150    ; game frames (60 Hz) Start must stay held while paused: 150 = 2.5 s. Range 2..255.
!CS_CNT = $7EF810
assert !CARGO_HOLD_FRAMES >= 2 && !CARGO_HOLD_FRAMES <= 255, "!CARGO_HOLD_FRAMES must be 2..255"

assert read1($00E03D) == $A5 && read1($00E03E) == $AA && read1($00E03F) == $D0 && read1($00E040) == $1F, "unexpected bytes at $00:E03D"
org $80E03D
    jmp cs_pause            ; was LDA $AA / BNE $E060 (the byte at $E040 is now unused)

org $80FE70
    assert read1($00FE70) == $00 && read1($00FE7F) == $00 && read1($00FE80) == $FF && read1($00FE9F) == $FF, "bank 00 tail is not free at $FE70"
cs_pause:                   ; m8 x8, D = 0, DB = $81 (stage task)
    jsr .orig
    jsl cs_hold             ; C = 1: skip done, play the normal unpause sounds
    bcc .ret
    lda #$42
    jsr.w $8709
    lda #$F4
    jmp.w $8709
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
    lda.b $A9               ; paused?
    beq .clear
    lda.b $98               ; Start held (pad 1 high byte, read in the NMI)
    and #$10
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
    clc
    rtl
.clear:
    lda #$00
    sta.l !CS_CNT
    clc
    rtl
.skip:
    lda #$00
    sta.l !CS_CNT
    stz.b $A9               ; unpause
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
    sec
    rtl
cs_hold_end:
    assert cs_hold_end <= $8C0000, "cargoskip code overflows bank 0B"
print "cargoskip: $80:FE70-", hex(cs_pause_end), " $8B:FF00-", hex(cs_hold_end), " hold ", dec(!CARGO_HOLD_FRAMES), " frames"
