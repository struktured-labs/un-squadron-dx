;; U.N. Squadron DX - Area 88 stage-advancing pilot quips (post-stage quote screen).
;; Part of the DX extras layer: assembled by tools/build.py into every "opt" build.
;;
;; Stock: the quote screen task at $04:D78B does LDY $00AF / LDA $F78E,Y / JSL $00:BD77.
;; $AF is the stage id; the table at $01:F78E holds message offset (id * 2) of stock messages 80-90.
;; $AE is the cleared-stage counter, BCD, set to $01 at new game ($00:B178) and incremented
;; AFTER the quote ($00:D322), and not incremented for convoy missions ($AF == $09).
;; So on the quote screen of the first clear, $AE == $01 (verified in Mesen2).
;;
;; This patch replaces the LDY/LDA at $04:D78B with JSL quip_select, which picks one of 19
;; scripts from pilot $D2, tier of $AE, convoy $AF == $09, and Mickey's plane $D3 == $02 (F-14D)
;; on tier 3. The 19 scripts live in bank $0E. The stock printer reads script bytes only from
;; bank $00 ($00:EA24 + offset), so every LDA $00:EA24,X in the printer is replaced by JSL to a
;; reader that, while a custom quip is active, reads bank $0E instead. Stock messages are unchanged.
;;
;; Custom flag $7EF823 (DX private WRAM, next to mapcash $7EF820-$7EF822):
;;   0 = stock, $80|n = pending custom script n (1..19), n = custom script n active.
;; quip_select sets pending. The printer entry points $00:BD85 and $00:BD9F convert pending to
;; active, and clear the flag for any other message, so the next stock message is stock again.
;; Cold boot clears the flag (the game does not clear $7EF800-$7EFFCF): the cold-boot option init
;; JSL at $00:8A5D (asm/lrsel.asm lr_cold) is chained through quip_cold.

lorom

!QFLAG = $7EF823
!QPERF = $7EF825            ; bit 0 = hit taken this stage, bit 1 = HP reached 1 this stage

;; ---- quote selector hook: $04:D78B LDY $00AF / LDA $F78E,Y (AC AF 00 B9 8E F7)
assert read1($04D78B) == $AC && read1($04D78C) == $AF && read1($04D78D) == $00, "quips: unexpected bytes at $04:D78B"
assert read1($04D78E) == $B9 && read1($04D78F) == $8E && read1($04D790) == $F7, "quips: unexpected bytes at $04:D78E"
org $84D78B
    jsl quip_select
    nop
    nop

;; ---- printer entry $00:BD85 and $00:BD9F: STA $0E94 / STZ $0EA3
assert read1($00BD85) == $8D && read2($00BD86) == $0E94 && read1($00BD88) == $9C && read2($00BD89) == $0EA3, "quips: unexpected bytes at $00:BD85"
org $80BD85
    jsl quip_enter
    nop
    nop
assert read1($00BD9F) == $8D && read2($00BDA0) == $0E94 && read1($00BDA2) == $9C && read2($00BDA3) == $0EA3, "quips: unexpected bytes at $00:BD9F"
org $80BD9F
    jsl quip_enter
    nop
    nop

;; ---- every printer read of $80:EA24,X (FastROM mirror of $00:EA24)
macro rdhook(addr)
    assert read1(<addr>) == $BF && read1(<addr>+1) == $24 && read1(<addr>+2) == $EA && read1(<addr>+3) == $80, "quips: unexpected printer read"
    org <addr>
    jsl quip_read
endmacro
macro ptrhook(addr)
    assert read1(<addr>) == $BF && read1(<addr>+1) == $24 && read1(<addr>+2) == $EA && read1(<addr>+3) == $80, "quips: unexpected pointer read"
    org <addr>
    jsl quip_ptr
endmacro
%ptrhook($80BDB7)
%rdhook($80BDCD)
%rdhook($80BEB6)
%rdhook($80BEC3)
%rdhook($80BED0)
%rdhook($80BED7)
%rdhook($80BF2B)
%rdhook($80BF33)
%rdhook($80BF3E)
%rdhook($80BF65)
%rdhook($80BF77)
%rdhook($80BF86)


;; ---- stage start: $04:DF14 STA $08 / LDA #$0A (player HP = 8). Clears the fight tracker.
assert read1($04DF14) == $85 && read1($04DF15) == $08 && read1($04DF16) == $A9 && read1($04DF17) == $0A, "quips: unexpected bytes at $04:DF14"
org $84DF14
    jsl quip_stage

;; ---- player hit, after HP is stored at $04:E1D2.
;; Rumble builds already replace $04:E1D5 (LDA #$04 / STA $1030) with JSL h_hit / NOP.
;; Non-rumble opt builds leave those bytes stock. quips.asm is assembled after rumble.asm,
;; so pick the chain from the bytes that are there.
if read1($04E1D5) == $22
    assert read1($04E1D6) == $59 && read1($04E1D7) == $FD && read1($04E1D8) == $89 && read1($04E1D9) == $EA, "quips: unexpected rumble hook at $04:E1D5"
    org $84E1D5
        jsl quip_hit_rumble
        nop
elseif read1($04E1D5) == $A9
    assert read1($04E1D6) == $04 && read1($04E1D7) == $8D && read1($04E1D8) == $30 && read1($04E1D9) == $10, "quips: unexpected bytes at $04:E1D5"
    org $84E1D5
        jsl quip_hit
        nop
else
    assert 0, "quips: $04:E1D5 is neither stock nor the rumble hook"
endif

;; ---- cold boot: $00:8A5D is JSL lr_cold ($84:FCD0) from asm/lrsel.asm
assert read1($008A5D) == $22 && read1($008A5E) == $D0 && read1($008A5F) == $FC && read1($008A60) == $84, "quips: $00:8A5D is not JSL lr_cold"
org $808A5D
    jsl quip_cold

;; ---- code: bank $05 $EC88-$EFFF, 889 zero bytes, zero in stock, not read in the stage surveys, unused by DX patches
org $85EC88
    assert read4($05EC88) == $00000000 && read4($05EF80) == $00000000, "quips: bank 05 $EC88 is not free"

quip_cold:
    php
    sep #$20
    lda #$00
    sta.l !QFLAG
    sta.l !QPERF
    plp
    jml $84FCD0             ; lr_cold, which returns with RTL

;; stage start. DP = player object. Displaced: STA $08 / LDA #$0A. Leaves A = $0A.
quip_stage:
    sta $08
    php
    sep #$20
    lda #$00
    sta.l !QPERF
    plp
    lda #$0A
    rtl

;; record a hit. HP has already been stored to $1008.
quip_hit:
    jsr quip_record
    lda #$04                ; displaced
    sta $1030               ; displaced
    rtl

;; rumble build: record, then the rumble hit handler, which does the displaced instructions.
quip_hit_rumble:
    jsr quip_record
    jml $89FD59             ; h_hit

quip_record:
    php
    sep #$20
    pha
    lda.l !QPERF
    ora #$01                ; hit taken
    sta.l !QPERF
    lda $1008
    cmp #$01
    bne .done
    lda.l !QPERF
    ora #$02                ; reached 1 HP
    sta.l !QPERF
.done:
    pla
    plp
    rts

;; printer entry. A = message offset (8-bit). Displaced: STA $0E94 / STZ $0EA3.
quip_enter:
    sta $0E94
    stz $0EA3
    php
    sep #$20
    pha
    lda.l !QFLAG
    bmi .pending
    lda #$00
    sta.l !QFLAG
    bra .done
.pending:
    and #$7F
    sta.l !QFLAG
.done:
    pla
    plp
    rtl

;; 16-bit A pointer lookup. X = message offset. Returns the script address in A.
quip_ptr:
    php
    sep #$20
    lda.l !QFLAG
    beq .stock
    rep #$30
    and #$00FF
    dec a
    asl a
    tax
    lda.l quip_ptrs,x
    plp
    rtl
.stock:
    rep #$20
    lda.l $80EA24,x
    plp
    rtl

;; 8-bit A script byte read. X = cursor.
quip_read:
    php
    sep #$20
    lda.l !QFLAG
    beq .stock
    cmp #$14                ; scripts 20-26 are the performance lines in bank $05
    bcs .perf
    lda.l $0E0000,x
    plp
    rtl
.perf:
    lda.l $050000,x
    plp
    rtl
.stock:
    lda.l $80EA24,x
    plp
    rtl

;; Returns A = stock message offset, and sets pending custom script when this is a pilot quote.
;; Entered in 8-bit A/X/Y (SEP #$30 at $04:D74A).
quip_select:
    php
    sep #$30
    phx
    phy
    lda.l !QPERF
    lsr a
    bcc .perf_flawless      ; bit 0 clear: no hits -> Flawless
    lsr a
    bcs .perf_danger        ; bit 1 set: reached 1 HP -> Danger
    bra .story
.perf_flawless:
    lda $00D2
    cmp #$01
    beq .fl_mickey
    cmp #$02
    beq .fl_greg
    lda #$13                ; script 20 Shin Flawless
    brl .pick
.fl_greg:
    lda #$18                ; script 25 Greg Flawless
    brl .pick
.fl_mickey:
    lda $00D3
    cmp #$02
    beq .fl_tomcat
    lda #$16                ; script 23 Mickey Flawless, other plane
    brl .pick
.fl_tomcat:
    lda #$15                ; script 22 Mickey Flawless, Tomcat
    brl .pick
.perf_danger:
    lda $00D2
    cmp #$01
    beq .dg_mickey
    cmp #$02
    beq .dg_greg
    lda #$14                ; script 21 Shin Danger
    brl .pick
.dg_mickey:
    lda #$17                ; script 24 Mickey Danger
    brl .pick
.dg_greg:
    lda #$19                ; script 26 Greg Danger
    brl .pick
.story:
    lda $00AF
    cmp #$09
    beq .convoy
    lda $00AE
    beq .t1
    cmp #$10
    bcs .t5
    cmp #$08
    bcs .t5
    cmp #$06
    bcs .t4
    cmp #$04
    bcs .t3
    cmp #$02
    bcs .t2
.t1:
    lda #$00
    bra .tier
.t2:
    lda #$01
    bra .tier
.t3:
    lda #$02
    bra .tier
.t4:
    lda #$03
    bra .tier
.t5:
    lda #$04
    bra .tier
.convoy:
    lda #$05
.tier:
    sta.l !QFLAG+1
    lda $00D2
    cmp #$01
    beq .mickey
    cmp #$02
    beq .greg
    lda.l !QFLAG+1
    bra .pick
.greg:
    lda.l !QFLAG+1
    clc
    adc #$0D
    bra .pick
.mickey:
    lda.l !QFLAG+1
    cmp #$05
    beq .mconvoy
    cmp #$02
    bne .mnorm
    lda $00D3
    cmp #$02
    beq .mtomcat
    lda #$09
    bra .pick
.mtomcat:
    lda #$08
    bra .pick
.mconvoy:
    lda #$0C
    bra .pick
.mnorm:
    lda.l !QFLAG+1
    cmp #$03
    bcc .mlo
    clc
    adc #$07
    bra .pick
.mlo:
    clc
    adc #$06
.pick:
    inc a
    ora #$80
    sta.l !QFLAG
    ldy $00AF
    lda $F78E,y
    ply
    plx
    plp
    rtl

;; ---- scripts: bank $0E $B835-$BD7F, 1355 zero bytes, zero in stock, not read in the stage surveys, unused by DX patches
org $8EB835
    assert read4($0EB835) == $00000000 && read4($0EBD7C) == $00000000, "quips: bank 0E $B835 is not free"

quip_ptrs:
    dw q00, q01, q02, q03, q04, q05
    dw q06, q07, q08, q09, q10, q11, q12
    dw q13, q14, q15, q16, q17, q18
    dw p0, p1, p2, p3, p4, p5, p6

macro q2(l1, l2)
    db $00, $C1, $72, $1E, $04, $03, $24, $05, $01
    db "<l1>//<l2>"
    db $06
endmacro
macro q1(l1)
    db $00, $C1, $72, $1E, $04, $03, $24, $05, $01
    db "<l1>"
    db $06
endmacro

q00: %q2("Kanzaki sold me out.", "I fly until I can buy out.")
q01: %q2("Every sortie costs more", "than it pays me back.")
q02: %q2("The sky is changing me.", "Ryoko feels far away.")
q03: %q2("This contract bleeds me dry.", "I still have to fly.")
q04: %q2("Project 4 is all that's left.", "Survive. Then get out.")
q05: %q1("Supply run. The debt stays.")
q06: %q2("Civilian life was dead.", "Now this is flying!")
q07: %q2("Ha! Did you see that?!", "That's why I came back!")
q08: %q2("Nothing beats a dogfight.", "Especially in a Tomcat!")
q09: %q2("Nothing beats a dogfight.", "Wish I had my Tomcat.")
q10: %q2("Come on, Project 4.", "I've been waiting for this!")
q11: %q2("Wingmen, stay with me.", "We finish this together!")
q12: %q2("Trucks? Fine by me.", "I'll take 'em all!")
q13: %q2("Just business, kid.", "Get paid and stay alive.")
q14: %q2("McCoy's prices are robbery.", "Still cheaper than dying.")
q15: %q2("Saki points. We burn it.", "Same bloody business.")
q16: %q2("Another sortie, another bill.", "Old dogs don't quit.")
q17: %q2("Project 4 burns to ash.", "Then we collect. Maybe.")
q18: %q2("Supply trucks pay the bills.", "Business is business.")
quip_end:
    assert quip_end <= $8EBD80, "quips: bank 0E block overflow"

;; ---- performance scripts: bank $05 $ED84-, after the selector code
org $85DCBD
    assert read4($05ED84) == $00000000 && read4($05EF80) == $00000000, "quips: bank 05 $DCBD is not free"
p0: %q2("Not a scratch on me.", "Ryoko would want that.")
p1: %q2("One hit from the end.", "Still breathing. Barely.")
p2: %q2("Not a scratch on the Tomcat!", "That's how a Tomcat flies!")
p3: %q2("Untouched! That's flying!", "Nobody laid a finger on me!")
p4: %q2("Ha! Still alive!", "One hit from going down!")
p5: %q2("No damage. Full pay.", "Clean job. That's profit.")
p6: %q2("Too close for comfort.", "Still alive, still owed.")
perf_end:
    assert perf_end <= $85E000, "quips: performance scripts overflow bank 05"
print "quips: story $8E:B835-", hex(quip_end), " perf $85:DCBD-", hex(perf_end)
