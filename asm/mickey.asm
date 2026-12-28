;; U.N. Squadron DX v5 - Mickey Simon gameplay tweaks.
;; Part of the DX extras layer: assembled by tools/build.py into every "opt" build
;; (fastrom-opt, fastrom-rumble-opt, fastrom-gamer-rumble-opt). Shin and Greg are unchanged.
;;
;; 1) Post-hit ("Danger") recovery. $04:DF5E loads the 16-bit timer $34 from the table at $01:F982,
;;    indexed by pilot * 16 + HP * 2 ($D2 = pilot: 0 Shin, 1 Mickey, 2 Greg; $08 = HP left).
;;    At 3 HP the table holds 240 (Shin), 240 (Mickey), 120 (Greg); with the 57-frame lead-in that is
;;    297 / 297 / 177 game frames. Mickey's 3 HP entry $01:F998 becomes 183: 57 + 183 = 240 frames = 4.00 s.
;;    Only that entry changes (Mickey at other HP values, Shin and Greg keep their stock timers).
;;
;; 2) Mickey-only reload barrels. The stage-script item spawn $02:825A reads the item id from $B8
;;    (record byte +4). Three hidden money drops (item 7) become reload barrels (item 3) for Mickey:
;;      Stage 02 Cavern          record $04:88F4, $BF == $88FC after the record is read
;;      Stage 04 Stealth Bomber  record $04:8E90, $BF == $8E98
;;      Stage 05 Forest          record $04:9452, $BF == $945A
;;    The script interpreter ($00:E061) advances $BF by 8 before it calls the record handler, and the
;;    stage scripts live in bank $04 ($C1). The hook only acts when $D2 == 1, $C1 == $04, $B8 == 7 and
;;    $BF is one of those three pointers, so every other item spawn is stock.
;;    Hook: $02:825A SEP #$30 / LDY $BA (E2 30 A4 BA) -> JSL mk_item. The hook runs the displaced
;;    instructions last and returns with RTL, so registers, widths and flags leave as in stock code.

lorom

;; ---- 1) Mickey 3 HP recovery timer: 240 -> 183
assert read2($01F998) == 240, "mickey: unexpected recovery timer at $01:F998"
assert read2($01F988) == 240 && read2($01F9A8) == 120, "mickey: unexpected Shin/Greg recovery timers"
org $81F998
    dw 183

;; ---- 2) item spawn hook
assert read4($02825A) == $BAA430E2, "mickey: unexpected bytes at $02:825A"
org $82825A
    jsl mk_item

;; ---- hook code: $8B:FFC4-$8B:FFFF, bank-0B tail zero fill after cargoskip ($8B:FF00-$8B:FFC3)
org $8BFFC4
    assert read4($0BFFC4) == $00000000 && read4($0BFFF0) == $00000000, "mickey: bank 0B tail is not free at $FFC4"
mk_item:
    php
    sep #$20                ; 8-bit A
    rep #$10                ; 16-bit X/Y
    pha
    lda $D2
    cmp #$01                ; Mickey?
    bne mk_done
    lda $C1
    cmp #$04                ; stage script bank
    bne mk_done
    lda $B8
    cmp #$07                ; money drop?
    bne mk_done
    rep #$20
    lda $BF
    cmp #$88FC
    beq mk_barrel
    cmp #$8E98
    beq mk_barrel
    cmp #$945A
    bne mk_done16
mk_barrel:
    sep #$20
    lda #$03                ; reload barrel
    sta $B8
    bra mk_done
mk_done16:
    sep #$20
mk_done:
    pla
    plp                     ; original A, flags and register widths
    sep #$30                ; displaced
    ldy $BA                 ; displaced
    rtl
mk_end:
    assert mk_end <= $8C0000, "mickey hook overflows bank 0B"
print "mickey: $8B:FFC4-", hex(mk_end)
