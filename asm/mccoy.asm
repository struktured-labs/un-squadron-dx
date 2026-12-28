;; U.N. Squadron DX - State-based McCoy shop dialogue (Area 88 arms dealer).
;; Part of the DX extras layer: assembled by tools/build.py after asm/quips.asm.
;;
;; WRAM used ($7EF830-$7EF836, reserved range $7EF830-$7EF83F):
;;   $7EF830 !MC_FLAG     0 = inactive, $80|n = pending script n (1..32), n = active
;;   $7EF831 !MC_BUYS     net campaign purchases (saturating 0..255; plane=+2, wpn=+1, ret=-1)
;;   $7EF832 !MC_VBUYS    net purchases in current shop visit (reset on shop entry)
;;   $7EF833 !MC_RETURNS  total weapon returns this campaign (saturating 0..255)
;;   $7EF834 !MC_RSTREAK  consecutive returns without a buy (reset on shop entry or buy)
;;   $7EF835 !MC_BUY_IDX  weapon buy-thanks rotation counter
;;   $7EF836 !MC_RET_IDX  return pissy-line mod-3 rotation counter
;; Reads !QPERF ($7EF825) from asm/quips.asm read-only (bit 0 = hit, bit 1 = 1 HP).

lorom

!MC_FLAG    = $7EF830
!MC_BUYS    = $7EF831
!MC_VBUYS   = $7EF832
!MC_RETURNS = $7EF833
!MC_RSTREAK = $7EF834
!MC_BUY_IDX = $7EF835
!MC_RET_IDX = $7EF836
!QPERF      = $7EF825

assert read1($008A5D) == $22, "mccoy: $00:8A5D is not JSL"
assert read1($00BD85) == $22, "mccoy: $00:BD85 is not JSL"
assert read1($00BD9F) == $22, "mccoy: $00:BD9F is not JSL"
assert read1($00BDB7) == $22, "mccoy: $00:BDB7 is not JSL"
assert read1($00BDCD) == $22, "mccoy: $00:BDCD is not JSL"
!PREV_COLD  = read3($008A5E)
!PREV_ENTER = read3($00BD86)
!PREV_PTR   = read3($00BDB8)
!PREV_READ  = read3($00BDCE)

org $808A5D
    jsl mccoy_cold

org $80BD85
    jsl mccoy_enter
org $80BD9F
    jsl mccoy_enter

org $80BDB7
    jsl mccoy_ptr
macro mrdhook(addr)
    assert read1(<addr>) == $22, "mccoy: expected JSL at printer read"
    org <addr>
    jsl mccoy_read
endmacro
%mrdhook($80BDCD)
%mrdhook($80BEB6)
%mrdhook($80BEC3)
%mrdhook($80BED0)
%mrdhook($80BED7)
%mrdhook($80BF2B)
%mrdhook($80BF33)
%mrdhook($80BF3E)
%mrdhook($80BF65)
%mrdhook($80BF77)
%mrdhook($80BF86)

;; new game: $00:B176 LDA #$01 / STA $AE
assert read1($00B176) == $A9 && read1($00B177) == $01 && read1($00B178) == $85 && read1($00B179) == $AE, "mccoy: unexpected bytes at $00:B176"
org $80B176
    jsl mccoy_newgame

;; shop entry: $00:B4B9 LDX $00D2 / LDA $8418,X
assert read1($00B4B9) == $AE && read2($00B4BA) == $00D2 && read1($00B4BC) == $BD && read2($00B4BD) == $8418, "mccoy: unexpected bytes at $00:B4B9"
org $80B4B9
    jsl mccoy_enter_shop
    nop
    nop

;; shop welcome prompt: $00:B50F LDA #$36 / JSR $BD85
assert read1($00B50F) == $A9 && read1($00B510) == $36 && read1($00B511) == $20 && read2($00B512) == $BD85, "mccoy: unexpected bytes at $00:B50F"
org $80B50F
    jsl mccoy_prompt
    nop

;; plane purchase thanks: $00:B57B LDA #$40 / JSR $BD85
assert read1($00B57B) == $A9 && read1($00B57C) == $40 && read1($00B57D) == $20 && read2($00B57E) == $BD85, "mccoy: unexpected bytes at $00:B57B"
org $80B57B
    jsl mccoy_buy_plane
    nop

;; weapon purchase thanks: $00:B6C6 LDA #$9A / JSR $BD85
assert read1($00B6C6) == $A9 && read1($00B6C7) == $9A && read1($00B6C8) == $20 && read2($00B6C9) == $BD85, "mccoy: unexpected bytes at $00:B6C6"
org $80B6C6
    jsl mccoy_buy_wpn
    nop

;; weapon sell/return: $00:B6EB LDA #$9E / JSR $BD85
assert read1($00B6EB) == $A9 && read1($00B6EC) == $9E && read1($00B6ED) == $20 && read2($00B6EE) == $BD85, "mccoy: unexpected bytes at $00:B6EB"
org $80B6EB
    jsl mccoy_sell_wpn
    nop

;; shop exit / mission start: $00:B6FB LDA #$92 / JSR $BD85
assert read1($00B6FB) == $A9 && read1($00B6FC) == $92 && read1($00B6FD) == $20 && read2($00B6FE) == $BD85, "mccoy: unexpected bytes at $00:B6FB"
org $80B6FB
    jsl mccoy_exit
    nop

;; ---- Code: bank $05 $EE20-$EFFF (480 zero bytes after quips.asm code)
org $85EE20
    assert read4($05EE20) == $00000000 && read4($05EFFC) == $00000000, "mccoy: bank 05 $EE20 is not free"

mccoy_ptr:
    php
    sep #$20
    lda.l !MC_FLAG
    beq .prev
    rep #$30
    and #$00FF
    dec a
    asl a
    tax
    lda.l mccoy_ptrs,x
    plp
    rtl
.prev:
    plp
    jml !PREV_PTR

mccoy_read:
    php
    sep #$20
    lda.l !MC_FLAG
    beq .prev
    cmp #$1D                ; scripts 29..32 live in bank $0E
    bcs .b0e
    lda.l $050000,x
    plp
    rtl
.b0e:
    lda.l $0E0000,x
    plp
    rtl
.prev:
    plp
    jml !PREV_READ

mc_tier:
    lda.l !MC_BUYS
    cmp #$06
    bcs .t2
    cmp #$03
    bcs .t1
    lda #$00
    rts
.t1:
    lda #$01
    rts
.t2:
    lda #$02
    rts

mc_inc_buys:
    lda.l !MC_BUYS
    cmp #$FF
    beq .done
    inc a
    sta.l !MC_BUYS
.done:
    rts

mccoy_prompt:
    php
    sep #$30
    jsr mc_tier
    inc a
    ora #$80
    sta.l !MC_FLAG
    plp
    lda #$36
    jml $80BD77

mccoy_buy_plane:
    php
    sep #$30
    jsr mc_inc_buys
    jsr mc_inc_buys
    lda.l !MC_VBUYS
    cmp #$FF
    beq .vok
    inc a
    sta.l !MC_VBUYS
.vok:
    lda #$00
    sta.l !MC_RSTREAK
    lda $00D3
    cmp #$02
    beq .tomcat
    lda #$10
    bra .go
.tomcat:
    lda #$11
.go:
    ora #$80
    sta.l !MC_FLAG
    plp
    lda #$40
    jml $80BD77

mccoy_buy_wpn:
    php
    sep #$30
    jsr mc_inc_buys
    lda.l !MC_VBUYS
    cmp #$FF
    beq .vok
    inc a
    sta.l !MC_VBUYS
.vok:
    lda #$00
    sta.l !MC_RSTREAK
    jsr mc_tier
    asl a
    asl a
    pha
    lda.l !MC_BUY_IDX
    pha
    inc a
    sta.l !MC_BUY_IDX
    pla
    and #$03
    clc
    adc $01,s
    plx
    clc
    adc #$04
    ora #$80
    sta.l !MC_FLAG
    plp
    lda #$9A
    jml $80BD77

mccoy_sell_wpn:
    php
    sep #$30
    lda.l !MC_BUYS
    beq .b0
    dec a
    sta.l !MC_BUYS
.b0:
    lda.l !MC_VBUYS
    beq .v0
    dec a
    sta.l !MC_VBUYS
.v0:
    lda.l !MC_RETURNS
    cmp #$FF
    beq .rok
    inc a
    sta.l !MC_RETURNS
.rok:
    lda.l !MC_RSTREAK
    cmp #$FF
    beq .sok
    inc a
    sta.l !MC_RSTREAK
.sok:
    cmp #$02
    bcs .esc
    lda.l !MC_RET_IDX
    pha
    inc a
    cmp #$03
    bcc .rwrap
    lda #$00
.rwrap:
    sta.l !MC_RET_IDX
    pla
    clc
    adc #$12
    bra .go
.esc:
    lda #$15
.go:
    ora #$80
    sta.l !MC_FLAG
    plp
    lda #$9E
    jml $80BD77

mccoy_exit:
    php
    sep #$30
    lda.l !QPERF
    bit #$02
    bne .x_danger
    cmp #$00
    bne .chk_convoy
    lda $00AE
    cmp #$02
    bcs .x_flawless
.chk_convoy:
    lda $00AF
    cmp #$09
    beq .x_convoy
    lda $00AE
    cmp #$07
    bcs .x_late
    lda $00D3
    cmp #$02
    beq .x_tomcat
    lda.l !MC_BUYS
    ora.l !MC_VBUYS
    beq .x_stingy
    lda.l !MC_BUYS
    cmp #$06
    bcs .x_vip
    lda $00D2
    cmp #$01
    beq .x_mickey
    cmp #$02
    beq .x_greg
    lda #$1E
    bra .go
.x_danger:
    lda #$16
    bra .go
.x_flawless:
    lda #$17
    bra .go
.x_convoy:
    lda #$18
    bra .go
.x_late:
    lda #$19
    bra .go
.x_tomcat:
    lda $00D2
    cmp #$01
    beq .x_mtomcat
    lda #$1B
    bra .go
.x_mtomcat:
    lda #$1A
    bra .go
.x_stingy:
    lda #$1C
    bra .go
.x_vip:
    lda #$1D
    bra .go
.x_mickey:
    lda #$1F
    bra .go
.x_greg:
    lda #$20
.go:
    ora #$80
    sta.l !MC_FLAG
    plp
    lda #$92
    jml $80BD77
mccoy_code_end:
    assert mccoy_code_end <= $85F000, "mccoy: code overflow bank 05 $EE20-$EFFF"

;; ---- Pointer table: bank $05 tail $FF80-$FFBF (64 bytes, 32 scripts)
org $85FF80
    assert read4($05FF80) == $00000000 && read4($05FFFC) == $00000000, "mccoy: bank 05 $FF80 is not free"
mccoy_ptrs:
    dw mc_p0, mc_p1, mc_p2, mc_b00, mc_b01, mc_b02, mc_b03, mc_b10
    dw mc_b11, mc_b12, mc_b13, mc_b20, mc_b21, mc_b22, mc_b23, mc_pl0
    dw mc_pl1, mc_r0, mc_r1, mc_r2, mc_r3, mc_x0, mc_x1, mc_x2
    dw mc_x3, mc_x4, mc_x5, mc_x6, mc_x7, mc_x8, mc_x9, mc_x10

;; ---- Lifecycle hooks in bank $05 $FFC0-$FFFF (after mccoy_ptrs)
org $85FFC0
mccoy_cold:
    php
    sep #$30
    ldx #$0F
    lda #$00
.clr:
    sta.l !MC_FLAG,x
    dex
    bpl .clr
    plp
    jml !PREV_COLD

mccoy_newgame:
    php
    sep #$30
    ldx #$06
    lda #$00
.clr:
    sta.l !MC_FLAG,x
    dex
    bpl .clr
    plp
    lda #$01
    sta $AE
    rtl
mccoy_life_end:
    assert mccoy_life_end <= $860000, "mccoy: $FFC0 overflow"

macro mc(txt)
    db $00, $74, $5C, $0A, $0A, $04, $01
    db "<txt>"
    db $06, $00
endmacro

org $85DE56
    assert read4($05DE56) == $00000000 && read4($05DFFC) == $00000000, "mccoy: bank $05 $DE56 is not free"
mc_p0: %mc("//Got cash:/Pick a/plane.")
mc_p1: %mc("//My steady/buyer!/Pick one.")
mc_p2: %mc("//Top VIP!/Best birds/for you!")
mc_b00: %mc("//Cash only./No/refunds!")
mc_b01: %mc("//Fell off a/truck./Yours now!")
mc_b02: %mc("//Sold! No/warranty/up there.")
mc_b03: %mc("//Pleasure/robbing/ya!")
mc_b10: %mc("//Now we're/talking/business!")
mc_b11: %mc("//Good eye!/Fresh off/the crate.")
mc_b12: %mc("//Keep that/cash/flowing!")
mc_b13: %mc("//My best/junk, just/for you!")
mccoy_B1_end:
    assert mccoy_B1_end <= $85E000, "mccoy: B1 overflow"

org $85E254
    assert read4($05E254) == $00000000 && read4($05E3FC) == $00000000, "mccoy: bank $05 $E254 is not free"
mc_b20: %mc("//VIP rate!/Still full/price.")
mc_b21: %mc("//Best buyer/in Area 88/Don't die.")
mc_b22: %mc("//Saved the/good stuff/for ya!")
mc_b23: %mc("//You pay/my rent,/ace!")
mc_pl0: %mc("/Big sale!//Don't/scratch/my paint!")
mc_pl1: %mc("/A Tomcat!//Cost me a/fortune to/smuggle!")
mc_r0: %mc("//No refunds/next time,/pal!")
mc_r1: %mc("//Think this/is a/rental/shop:!")
mc_r2: %mc("//Quit/wasting/my time!")
mc_r3: %mc("//Touch it/again and/I charge/you rent!")
mccoy_B2_end:
    assert mccoy_B2_end <= $85E400, "mccoy: B2 overflow"

org $85E692
    assert read4($05E692) == $00000000 && read4($05E7FC) == $00000000, "mccoy: bank $05 $E692 is not free"
mc_x0: %mc("/One HP/last run://Buy armor/next time!")
mc_x1: %mc("/Zero hits/last run!//Bad for my/repairs!")
mc_x2: %mc("/Convoy/raid://Bring me/the loot!")
mc_x3: %mc("/Project 4://Survive so/you can/pay me!")
mc_x4: %mc("/Mickey in/a Tomcat!//Worth/every/dime!")
mc_x5: %mc("/Nice/Tomcat!//Don't/wreck it!")
mc_x6: %mc("/No sale://Cheapskate/Good luck!")
;; ---- Shop entry + printer entry in bank $05 after B3 ($E7CE-$E7FF)
mccoy_enter:
    php
    sep #$20
    pha
    lda.l !MC_FLAG
    bmi .pending
    lda #$00
    sta.l !MC_FLAG
    bra .chain
.pending:
    and #$7F
    sta.l !MC_FLAG
.chain:
    pla
    plp
    jml !PREV_ENTER
mccoy_B3_end:
    assert mccoy_B3_end <= $85E800, "mccoy: B3 overflow"

org $8EBCA2
    assert read4($0EBCA2) == $00000000 && read4($0EBD7C) == $00000000, "mccoy: bank $0E $BCA2 is not free"
mc_x7: %mc("/Come back/in one/piece, my/goldmine!")
mc_x8: %mc("/Fly safe,/Shin.//Pay off/that debt!")
mc_x9: %mc("/Give 'em/hell,/Mickey!")
mc_x10: %mc("/Cash up/front next/time,/Greg!")
mccoy_enter_shop:
    php
    sep #$20
    lda #$00
    sta.l !MC_VBUYS
    sta.l !MC_RSTREAK
    plp
    ldx $00D2
    lda $8418,x
    rtl

mccoy_B0E_end:
    assert mccoy_B0E_end <= $8EBD80, "mccoy: B0E overflow"

print "mccoy: code $85:EE20-", hex(mccoy_code_end), " B1-", hex(mccoy_B1_end), " B2-", hex(mccoy_B2_end), " B3-", hex(mccoy_B3_end), " B0E-", hex(mccoy_B0E_end)
