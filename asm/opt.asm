;; U.N. Squadron (USA) - performance patch, on top of Vitor Vilela's FastROM v1.0 (with or without rumble.asm).
;;
;; Every routine here is a drop-in replacement that produces the same RAM results as the original code (verified by
;; deterministic replays that compare WRAM against the unpatched build, see test/equiv.lua). Only CPU time changes.
;; Profiles and measurements: README.md, "Performance".
;;
;; Free ROM used (never read or executed in any stage, boot, map or shop; test/survey.lua UNS_PROF=all):
;;   $0A:FD88-$0A:FFE7 (zero fill; $0A:FFE8+ is read by the game), $08:FE4D-$08:FFFF and $0B:FE7E-$0B:FFFF (zero fill),
;;   $00:FD60-$00:FEDF (the stock ROM's alternating $FF/$00 32-byte fill after Vitor's FastROM stubs; $00:FEE0 is a
;;   lone $20 we leave alone).
;;
;; Hooks (original bytes asserted below):
;;   $00:E8B5  OAM / metasprite builder         -> JSL oam_build : RTS              (code $8A:FD88)
;;   $00:E301, $00:E36C  bullet-vs-enemy inner loops -> JSR col_chain : BRA next  (code $80:FD60, bank 0 tail)
;;   $00:E306, $00:E341, $00:E343, $00:E371, $00:E3C6, $00:E3D0  loop exits of the same two bodies (see section)
;;   $00:E12D  object dispatcher                -> JML disp ... JML $80:E169       (code $8B:FE7E)
;;   $03:F943  scroll-follow adjust of objects  -> JML scrolladj ... JML $83:F976  (code $88:FE4D)

lorom

macro hookcheck(addr, b0, b1, b2, b3, b4)
    assert read1(<addr>) == <b0> && read1(<addr>+1) == <b1> && read1(<addr>+2) == <b2> && read1(<addr>+3) == <b3> && read1(<addr>+4) == <b4>, "unexpected bytes at hook <addr>"
endmacro

;; ======================================================================================================================
;; OAM builder.
;;
;; Original ($00:E8B5, task at $00:C7C0, once per game frame): set Y=$E0 in all 128 OAM entries of the buffer at
;; $0900, zero the 32-byte high table at $0B00, then walk the 64 object slots ($1000-$1FC0, 64 bytes each) twice -
;; first objects whose type byte has bits 7-5 = 111, then those with 110 - forwards on even game frames ($69),
;; backwards on odd ones (sprite flicker order), and draw each object's metasprite ($00:E956): a list in bank $88
;; (count, then 4 bytes per piece: x, y, tile, attr) offset by the object's 16-bit position, culled when
;; y+15 >= $EF, high-table bits OR'ed in with a shift loop. Stops at 128 sprites. ~250 CPU cycles per piece plus
;; ~62 cycles per slot for the two scans and ~2,800 cycles of clearing every frame: 27-35% of all CPU time in a stage.
;;
;; Replacement: same order, same culling, same output bytes, but
;;   - slots are tested 4 per index step (one 16-bit add per 4 slots instead of per slot); the 110 pass reuses the
;;     same scan with the type byte XOR $20,
;;   - the per-piece path keeps the object's position pre-biased so sign extension is one EOR, writes tile+attr with
;;     one 16-bit add (the carry into the name-table bit is the same as the original's ADC chain), and builds the
;;     high table by rotating 2 bits per sprite into an accumulator flushed every 4 sprites (no shift loop),
;;   - only the unused entries get Y=$E0 (used entries are fully overwritten either way), and only the unused part of
;;     the high table is zeroed.
;; Result in $0900-$0B1F and $B7 is identical. Scratch $20-$2E differs (dead: rewritten before any read, checked with
;; test/liveness.lua). Exit flags: C=1 like the original (the caller at $00:DAB5 feeds C into the RNG at $00:DAB8).
;; ======================================================================================================================
%hookcheck($00E8B5, $C2, $10, $A2, $00, $09)       ; REP #$10 / LDX #$0900
org $00E8B5
    jsl oam_build
    rts

org $8AFD88
    assert read1($0AFD88) == $00 && read1($0AFFE7) == $00, "bank 0A tail is not free"

;; DP scratch (D = 0) while building
!OX   = $20     ; 16-bit object X - $80
!OY   = $22     ; 16-bit object Y - $71   (= Y + $0F - $80)
!TBW  = $24     ; 16-bit: tile base lo | (tile base hi & 1) << 8
!ABW  = $26     ; 16-bit: 0 | attribute base << 8
!KEY  = $29     ; $00 = pass "111", $20 = pass "110"
!HACC = $2A     ; high-table accumulator
!HIP  = $2B     ; 16-bit pointer to the next high-table byte ($0B00..)
!CNT  = $2E     ; pieces left

oam_build:                  ; m8 x8, D = 0 (JSL from $00:E8B5)
    phb
    lda #$88                ; metasprite lists
    pha
    plb
    rep #$10
    ldy #$0000              ; Y = OAM byte index (4 * sprites so far)
    stz.b !HIP
    lda #$0B
    sta.b !HIP+1
    stz.b !KEY
    lda.b $69               ; game frame counter: even = forwards, odd = backwards
    lsr
    bcs .rev
    jsr scan_fwd
    lda #$20
    sta.b !KEY
    jsr scan_fwd
    bra oam_finish
.rev:
    jsr scan_rev
    lda #$20
    sta.b !KEY
    jsr scan_rev
    ; fall through

oam_finish:                 ; m8 x16, Y = 4 * sprites
    rep #$20
    tya
    and.w #$000C
    beq .whole
    tax                     ; X = 4 * sprites in the partial group: shift the accumulator down for the rest
    sep #$20
    lda.b !HACC
-   lsr
    lsr
    inx
    inx
    inx
    inx
    cpx.w #$0010
    bne -
    sta (!HIP)
    inc.b !HIP
.whole:
    sep #$20
    ldx.b !HIP              ; zero the rest of the high table
    cpx.w #$0B20
    bcs +
-   stz.w $0000,x
    inx
    cpx.w #$0B20
    bne -
+   rep #$20
    tya
    lsr
    lsr
    sep #$20
    sta.b $B7               ; sprite count, as the original leaves it
    tyx                     ; unused entries: Y = $E0 (off screen); singles up to a multiple of 8, then 8 at a time
.one:
    cpx.w #$0200
    bcs .cleared
    txa
    and #$1F
    beq .chunk
    lda #$E0
    sta.w $0901,x
    inx
    inx
    inx
    inx
    bra .one
.chunk:
    lda #$E0
    sta.w $0901,x
    sta.w $0905,x
    sta.w $0909,x
    sta.w $090D,x
    sta.w $0911,x
    sta.w $0915,x
    sta.w $0919,x
    sta.w $091D,x
    rep #$21
    txa
    adc.w #$0020
    tax
    sep #$20
    cpx.w #$0200
    bne .chunk
.cleared:
    sep #$10
    clv
    sec                     ; original exits with C = 1 (CMP at the end of its scan loop)
    plb
    rtl

;; Scan the 64 slots, 4 per index step; draw slots whose (type EOR KEY) >= $E0.
scan_fwd:                   ; m8 x16
    ldx.w #$1000
.g: lda.b $00,x
    eor.b !KEY
    cmp #$E0
    bcs .s0
.c0: lda.b $40,x
    eor.b !KEY
    cmp #$E0
    bcs .s1
.c1: lda.b $80,x
    eor.b !KEY
    cmp #$E0
    bcs .s2
.c2: lda.b $C0,x
    eor.b !KEY
    cmp #$E0
    bcs .s3
.c3: rep #$21
    txa
    adc.w #$0100
    tax
    sep #$20
    cpx.w #$2000
    bne .g
    rts
.s0: lda #$00
    jsr draw_obj
    bra .c0
.s1: lda #$40
    jsr draw_obj
    bra .c1
.s2: lda #$80
    jsr draw_obj
    bra .c2
.s3: lda #$C0
    jsr draw_obj
    bra .c3

scan_rev:                   ; m8 x16: $1FC0, $1F80, ... $1000
    ldx.w #$1F00
.g: lda.b $C0,x
    eor.b !KEY
    cmp #$E0
    bcs .s3
.c3: lda.b $80,x
    eor.b !KEY
    cmp #$E0
    bcs .s2
.c2: lda.b $40,x
    eor.b !KEY
    cmp #$E0
    bcs .s1
.c1: lda.b $00,x
    eor.b !KEY
    cmp #$E0
    bcs .s0
.c0: rep #$21
    txa
    sbc.w #$00FF            ; C = 0: X - $100
    tax
    sep #$20
    cpx.w #$0F00
    bne .g
    rts
.s3: lda #$C0
    jsr draw_obj
    bra .c3
.s2: lda #$80
    jsr draw_obj
    bra .c2
.s1: lda #$40
    jsr draw_obj
    bra .c1
.s0: lda #$00
    jsr draw_obj
    bra .c0

;; Draw one object. A = slot offset in the group, X = group base, Y = OAM index. Keeps X; advances Y.
;; At 128 sprites: drops its own frame, the PHX and the scan's return address and jumps to oam_finish (the original
;; also abandons both passes there).
draw_obj:
    phx
    rep #$21
    and.w #$00FF
    adc $01,s
    tax                     ; X = slot
    sep #$20
    lda.b $27,x             ; attribute base: object attr, plus global priority $BC unless the object sets its own
    bit #$30
    bne +
    ora.b $BC
+   sta.b !ABW+1
    lda.b $07,x             ; hit flash: palette 7
    beq +
    lda #$0E
    tsb.b !ABW+1
+   stz.b !ABW
    lda.b $28,x
    sta.b !TBW
    lda.b $29,x
    and #$01
    sta.b !TBW+1
    rep #$21
    lda.b $14,x
    sbc.w #$0070            ; C = 0: Y - $71
    sta.b !OY
    lda.b $11,x
    sec
    sbc.w #$0080
    sta.b !OX
    lda.b $2C,x
    tax                     ; X = metasprite list (bank $88)
    sep #$20
    lda.w $8000,x
    sta.b !CNT
.piece:
    tdc                     ; A = 0 (D = 0): B stays 0 for the 16-bit adds
    lda.w $8002,x           ; y offset (signed) ^ $80 + (Y - $71) = y + $0F
    eor #$80
    rep #$21
    adc.b !OY
    cmp.w #$00EF
    bcs .skip               ; off screen vertically: same test as the original
    sbc.w #$000E            ; C = 0: -$0F
    sep #$20
    sta.w $0901,y
    tdc
    lda.w $8001,x           ; x offset (signed) ^ $80 + (X - $80)
    eor #$80
    rep #$21
    adc.b !OX
    sep #$20
    sta.w $0900,y
    xba                     ; C = bit 8 of x
    lsr
    ror.b !HACC
    lda.w $8004,x           ; C = size bit
    lsr
    ror.b !HACC
    rep #$21
    lda.w $8003,x           ; tile | attr << 8
    and.w #$F0FF
    adc.b !TBW              ; tile + base; high byte: attr.hi4 + (base hi & 1) + carry
    and.w #$F1FF            ; keep bit 0 (= (base hi + carry) & 1, as the original), drop the carry-out bit
    ora.b !ABW
    sta.w $0902,y
    sep #$20
    iny
    iny
    iny
    iny
    tya
    bit #$0C
    bne .next
    lda.b !HACC             ; 4 sprites done: store their high-table byte
    sta (!HIP)
    inc.b !HIP
    cpy.w #$0200
    beq .full
    bra .next
.skip:
    sep #$20
.next:
    inx
    inx
    inx
    inx
    dec.b !CNT
    bne .piece
    plx
    rts
.full:
    rep #$20
    pla                     ; PHX
    pla                     ; return into the scan
    pla                     ; return into oam_build
    sep #$20
    jmp oam_finish

oam_end:
    assert oam_end <= $8AFFE8, "OAM code overflows the bank 0A tail"
print "opt OAM code: $8AFD88-", hex(oam_end)

;; ======================================================================================================================
;; Collision: player bullets vs enemies ($00:E24E, the $B3 = 0 path; per game frame from the stage task $00:C725).
;;
;; Original: for every enemy slot X whose type byte & $8C == $88 (8 slots $14C0-$1680 when $C5 != 0, 37 slots
;; $16C0-$1FC0), walk all 14 player-shot slots Y = $1080..$13C0 and run the pair body for each shot with
;; type & $88 == $88. Each step of that inner walk costs ~30 cycles even for an empty shot slot: 14 x 30 cycles per
;; live enemy, every frame.
;; Replacement: the same walk, unrolled (an empty slot costs LDA abs + BPL = 7 cycles). The pair bodies are the
;; original code, called with JSR; only their two exits are changed into RTS with C = 0 (next shot) or C = 1 (next
;; enemy). Every flag is still re-read at the moment the original would read it (handlers may create or remove shots
;; and enemies), so the sequence of hit tests and handler calls is the same.
;; ======================================================================================================================
org $80E352
col_next_a:                 ; original "next enemy" code of the $14C0-$1680 loop
org $80E3DF
col_next_b:                 ; original "next enemy" code of the $16C0-$1FC0 loop
%hookcheck($00E301, $A0, $80, $10, $B9, $00)       ; LDY #$1080 / LDA $0000,y ...
org $80E301
    jsr col_chain
    bra col_next_a
col_brk_a:                  ; $00:E306: enemy handler left $07,x = 0 -> next enemy
    sec
    rts
%hookcheck($00E33F, $B5, $07, $F0, $0F, $C2)       ; LDA $07,x / BEQ $E352
org $80E341
    beq col_brk_a
org $80E343                 ; was: Y += $40, loop -> next shot
    sep #$20
    clc
    rts

%hookcheck($00E36C, $A0, $80, $10, $B9, $00)
org $80E36C
    jsr col_chain
    bra col_next_b
col_brk_b:                  ; $00:E371: return point of the kill handler (was $00:E3DF) -> next enemy
    sec
    rts
assert read1($00E3C6) == $F4 && read2($00E3C7) == $E3DE, "unexpected bytes at $00:E3C6"
org $80E3C6
    pea col_brk_b-1         ; kill handler RTLs to $80:E371 instead of $80:E3DF
%hookcheck($00E3D0, $C2, $20, $98, $18, $69)
org $80E3D0                 ; was: Y += $40, loop -> next shot
    sep #$20
    clc
    rts

org $80FD60
    assert read1($00FD60) == $00 && read1($00FD7F) == $00 && read1($00FD80) == $FF && read1($00FEDF) == $FF, "bank 00 tail is not free"
macro colslot(s)
    lda.w <s>
    bpl ?n
    and #$08
    beq ?n
    ldy.w #$0000+<s>
    jsr col_body
    bcc ?n
    rts
?n:
endmacro
col_chain:                  ; m8 x16, D = 0, X = enemy slot
    %colslot($1080)
    %colslot($10C0)
    %colslot($1100)
    %colslot($1140)
    %colslot($1180)
    %colslot($11C0)
    %colslot($1200)
    %colslot($1240)
    %colslot($1280)
    %colslot($12C0)
    %colslot($1300)
    %colslot($1340)
    %colslot($1380)
    %colslot($13C0)
    rts
col_body:                   ; the two original pair bodies, by enemy range
    cpx.w #$16C0
    bcs +
    jmp.w $E30D
+   jmp.w $E378
col_end:
    assert col_end <= $80FE70, "collision code overflows into cargoskip ($80:FE70)"
print "opt collision code: $80FD60-", hex(col_end)

;; ======================================================================================================================
;; Object dispatcher ($00:E12D; per game frame after collision).
;;
;; Original: for the 65 slots $0FC0-$1FC0: D = slot; if type bit 7: decrement timer $07 if non-zero and JML to the
;; slot's handler ($01-$03, bank | $80) with return to the loop; then INC $002E (slot counter read by handlers) and
;; D += $40. ~37 cycles per empty slot.
;; Replacement: when D reaches a $100-aligned slot ($1000, $1100, ...), four slots are tested with one 16-bit OR of
;; their type bytes; if none is active, $002E += 4 and D += $100 (~13 cycles per slot). Any group with an active slot,
;; and the first slot $0FC0, go through the original per-slot code, unchanged, so each handler is entered exactly as
;; before: same D, A ($03 | $80, high byte = slot high byte), X/Y untouched, C = 0 / V = 0 (first slot: the caller's),
;; $002E = slot index, same stack depth (we JML in and out).
;; ======================================================================================================================
%hookcheck($00E12D, $0B, $C2, $30, $64, $2E)       ; PHD / REP #$30 / STZ $2E
org $00E12D
    jml disp

org $8BFE7E
    assert read1($0BFE7E) == $00 && read1($0BFFFF) == $00, "bank 0B tail is not free"
disp:
    phd
    rep #$30
    stz.b $2E
    lda.w #$0FC0
.slot:                      ; m16 x16, A = slot
    tcd
    sep #$30
    lda.b $00
    bit #$80
    beq .adv
    lda.b $07
    beq +
    dec.b $07
+   lda.b $01
    sta.w $0000
    lda.b $02
    sta.w $0001
    lda.b $03
    ora #$80
    sta.w $0002
    phk
    pea .adv-1
    jml [$0000]
.adv:
    rep #$30
    inc.w $002E
    tdc
    clc
    adc.w #$0040
    cmp.w #$2000
    beq .done
    bit.w #$00FF
    bne .slot
.grp:                       ; A = $100-aligned slot
    tcd
    lda.b $00
    ora.b $40
    ora.b $80
    ora.b $C0
    bit.w #$0080
    bne .first
    lda.w $002E
    clc
    adc.w #$0004
    sta.w $002E
    tdc
    adc.w #$0100            ; C = 0
    cmp.w #$2000
    bne .grp
.done:
    jml $80E169             ; SEP #$30 / PLD / RTS
.first:
    tdc
    bra .slot
disp_end:
    assert disp_end <= $8BFF00, "dispatcher overflows into cargoskip ($8B:FF00)"
print "opt dispatcher code: $8BFE7E-", hex(disp_end)

;; ======================================================================================================================
;; Scroll-follow adjust ($03:F943, called by many bank-3 object handlers with D = the calling slot).
;;
;; Original: delta = [$30] - [$11] of the caller (stored at $0000); then, for all 65 slots $0FC0-$1FC0 whose
;; type & $90 == $90, X position $11 += delta. ~31 cycles per slot.
;; Replacement: same arithmetic; slots tested 4 at a time with one OR (no bit 7 -> no candidate). Exit state as the
;; original: X = $2000, A = $2000, $0000 = delta, P restored (we JML back to its PLD / PLP / RTS).
;; ======================================================================================================================
%hookcheck($03F943, $08, $C2, $30, $38, $A5)       ; PHP / REP #$30 / SEC / LDA $30
org $03F943
    jml scrolladj

org $88FE4D
    assert read1($08FE4D) == $00 && read1($08FFFF) == $00, "bank 08 tail is not free"
macro scrollslot(o)
    lda.b <o>,x
    and #$90
    cmp #$90
    bne ?n
    rep #$21
    lda.b <o>+$11,x
    adc.b $00
    sta.b <o>+$11,x
    sep #$20
?n:
endmacro
scrolladj:
    php
    rep #$30
    sec
    lda.b $30
    sbc.b $11
    sta.w $0000
    phd
    lda.w #$0000
    tcd
    sep #$20
    ldx.w #$0FC0
    %scrollslot($00)        ; slot $0FC0
    ldx.w #$1000
.grp:                       ; m8 x16
    lda.b $00,x
    ora.b $40,x
    ora.b $80,x
    ora.b $C0,x
    bpl .next
    %scrollslot($00)
    %scrollslot($40)
    %scrollslot($80)
    %scrollslot($C0)
.next:
    rep #$21
    txa
    adc.w #$0100
    tax
    sep #$20
    cpx.w #$2000
    bne .grp
    rep #$20                ; A = $2000 as the original leaves it
    txa
    sep #$20
    jml $83F976             ; PLD / PLP / RTS
scroll_end:
    assert scroll_end <= $890000, "scroll code overflows bank 08"
print "opt scroll code: $88FE4D-", hex(scroll_end)
