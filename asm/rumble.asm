;; U.N. Squadron (USA) - SNES rumble (Limited Run Games "SNES Rumble" protocol), port 1 only.
;; Applies on top of Vitor Vilela's FastROM v1.0 patch (github.com/VitorVilela7/fastrom) or on the stock ROM:
;; every hook site below has the same bytes in both (checked by the asserts).
;;
;; Protocol (as decoded by the MiSTer SNES core rtl/ioport.sv and Mesen2 SnesRumbleController, same as
;; Trinea DX / RCR SNES): after the pad read, 16 bits MSB first on port-1 IOBit (WRIO $4201 bit 6), each bit
;; written and then clocked by one $4016 read. Byte 1 = $72 (sentry), byte 2 = level: high nibble = strong
;; (large) motor, low nibble = weak motor. WRIO bit 7 is 1 on every write and WRIO is left at $FF.
;; Before the packet: wait for auto-joypad to finish, fresh manual latch + 16 read clocks (LRG player.a / RCR /
;; Trinea DX). A normal pad has no pin-6 line, so on a plain pad the extra writes/reads change nothing.
;;
;; Frame step: at the end of the game's NMI ($00:836D, where the normal path - after the game's own $4212 wait and
;; $4218/$421A read - and the lag-frame path meet), so it runs on every NMI, 60 Hz, lag frames included. The MiSTer
;; core clears the level at every latch, so while a pulse runs the level is re-sent every frame; when it ends two
;; $7200 (off) packets follow for emulators that keep the last level. Nothing is sent otherwise.
;;
;; Events (rank = priority; a running pulse is replaced only by a higher rank, never restarted by the same rank):
;;   1 special weapon fired (bomb, missiles, ...)   $04:E7BC (LDX $00F5 / DEC $00DD,X: ammo spent)
;;   2 Mega Crush fired (weapon type $0A)           $04:E7BC
;;   3 big explosion (sound $43: boss / large enemy destroyed)  $03:FDE2 (panned SFX enqueue)
;;   4 player hit (energy lost, DANGER)             $04:E1D5 (LDA #$04 / STA $1030)
;;   5 player shot down                             $04:E1EE (LDA #$01 / STA $00AB)
;; Paused ($00A9 bit 7): pulse cancelled, off packets sent, new events ignored.
;; Attract/demo ($00A7 non-zero; the game itself tests this as zero vs non-zero — it is
;; $88 through the intro/title/demo loop, set at $00:9016, and 0 during a real game,
;; cleared at $00:AED8): same cancel + off-packet flush, including the frame after
;; $00A7 drops so Start cannot leave a pulse running into the next screen.

lorom

!R      = $7EF800           ; 16 bytes of WRAM the game never writes (Mesen2 write map, whole boot+stage+boss run)
!R_POS  = !R+0              ; index+1 of the next level in rum_env (0 = idle)
!R_RANK = !R+1              ; rank (= event id) of the running pulse
!R_OFF  = !R+2              ; off packets still to send
!R_SIG  = !R+3              ; 2 bytes, $A5 $5A once initialised (power-on WRAM is garbage)
!R_CNT  = !R+5              ; pulses started (mod 256, tests)
!R_EV   = !R+6              ; last event started (tests)
!R_LAST = !R+7              ; level of the last packet sent (tests)
!R_ON   = !R+8              ; consecutive frames with a non-zero packet
!R_CD   = !R+9              ; cooldown after the hard cap / bucket trip: new events ignored
!R_ACC  = !R+10             ; leaky bucket (+2 per rumbling frame, -1 per frame)
!R_TMP  = !R+11             ; scratch (rum_limit)
!R_TICK = !R+12             ; frame steps run (mod 256, tests)
!R_LEFT = !R+13             ; frames left in the current envelope pair
!R_DEMO = !R+14             ; 1 while attract/demo is (or just was) active, for leave flush
!RUM_CAP = 90               ; hard max continuous rumble (frames)
!RUM_ACC = 240              ; bucket limit (= 120 frames net rumble in a short window)
!RUM_CDN = 30               ; cooldown frames
!WRIO   = $004201
!JOY0   = $004016
!HVBJOY = $004212
if defined("RUMBLE_ROW")
!RUM_OFF = $7EF816          ; DX options row RUMBLE (asm/lrsel.asm): 1 = muted, 0 = on (the default; Trinea DX also keeps
                            ; an inverted "rumble off" bit so a blank / default state means rumble on)
endif
!PAUSE  = $7E00A9           ; bit 7 set while the game is paused
!DEMO   = $7E00A7           ; non-zero during attract/intro/title/demo; 0 in a real game

!EV_SPECIAL = 1
!EV_MEGA    = 2
!EV_BOOM    = 3
!EV_HIT     = 4
!EV_DEATH   = 5
!MEGA_TYPE  = $0A           ; weapon type (in $00E8,x) of Mega Crush
!SFX_BOOM   = $43           ; big explosion sound

macro hookcheck(addr, b0, b1, b2, b3, b4)
    assert read1(<addr>) == <b0> && read1(<addr>+1) == <b1> && read1(<addr>+2) == <b2> && read1(<addr>+3) == <b3> && read1(<addr>+4) == <b4>, "unexpected bytes at hook <addr>"
endmacro

;; ================= hooks into the original code =================
%hookcheck($00836D, $A9, $88, $85, $6A, $E6)      ; LDA #$88 / STA $6A / INC $6B
org $00836D
    jsl rum_nmi

%hookcheck($04E1D5, $A9, $04, $8D, $30, $10)      ; LDA #$04 / STA $1030
org $04E1D5
    jsl h_hit
    nop

%hookcheck($04E1EE, $A9, $01, $8D, $AB, $00)      ; LDA #$01 / STA $00AB
org $04E1EE
    jsl h_death
    nop

%hookcheck($04E7BC, $AE, $F5, $00, $DE, $DD)      ; LDX $00F5 / DEC $00DD,X
org $04E7BC
    jsl h_special
    nop : nop

%hookcheck($03FDE2, $AE, $72, $00, $9D, $E0)      ; LDX $0072 / STA $0BE0,X
org $03FDE2
    jsl h_sfx
    nop : nop

;; ================= new code: bank $09 tail (zero fill, never read by the game), run from the $89 mirror =====
org $89FD40
    assert read1($09FD40) == $00 && read1($09FFFF) == $00, "bank 09 tail is not free"

macro enter()               ; save everything, A8 X8, B = 0
    php
    rep #$30
    pha
    phx
    phy
    sep #$30
    lda #$00
    xba
endmacro
macro leave()
    rep #$30
    ply
    plx
    pla
    plp
endmacro

rum_nmi:                    ; A8 X8, DB = K, D = 0
    %enter()
    jsr rum_tick
    %leave()
    lda #$88                ; replaced: LDA #$88 / STA $6A
    sta $6A
    rtl

h_hit:                      ; player loses energy and goes into DANGER (both damage paths)
    %enter()
    lda #!EV_HIT
    jsr rum_start
    %leave()
    lda #$04                ; replaced
    sta $1030
    rtl

h_death:                    ; hit while in DANGER (or energy run out): plane shot down
    %enter()
    lda #!EV_DEATH
    jsr rum_start
    %leave()
    lda #$01                ; replaced
    sta $00AB
    rtl

h_special:                  ; A8 X8: a special weapon was launched, ammo of slot $00F5 about to be spent
    %enter()
    lda.l $7E00F5
    tax
    lda.l $7E00E8,x
    ldy #!EV_SPECIAL
    cmp #!MEGA_TYPE
    bne +
    ldy #!EV_MEGA
+   tya
    jsr rum_start
    %leave()
    ldx $00F5               ; replaced
    dec $00DD,x
    rtl

h_sfx:                      ; A8 X8, A = sound id (panned SFX enqueue)
    cmp #!SFX_BOOM
    bne +
    %enter()
    lda #!EV_BOOM
    jsr rum_start
    %leave()
+   ldx $0072               ; replaced
    sta $0BE0,x
    rtl

;; ---- state ----
rum_init:
    lda #$00
    ldx #14
-   sta.l !R,x
    dex
    bpl -
    lda #$A5
    sta.l !R_SIG
    lda #$5A
    sta.l !R_SIG+1
    rts

rum_check:                  ; Z set = state valid
    lda.l !R_SIG
    cmp #$A5
    bne +
    lda.l !R_SIG+1
    cmp #$5A
+   rts

;; ---- envelopes: (level $SW, frames) pairs, 0-terminated; 60 Hz frames ----
rum_env:
env_special: db $88,6, $66,4, 0                          ; 10 frames
env_mega:    db $AA,6, $CC,10, $AA,6, $88,8, 0            ; 30 frames
env_boom:    db $FF,12, $CC,8, $88,8, 0                   ; 28 frames
env_hit:     db $CA,14, $97,6, $64,4, 0                   ; 24 frames
env_death:   db $FF,20, $DD,8, $AA,6, $77,6, 0            ; 40 frames
rum_env_end:
    assert rum_env_end-rum_env < 255, "envelopes too long"
env_start:                  ; index+1 of each event's first pair (event 0 unused)
    db 0
    db env_special-rum_env+1
    db env_mega-rum_env+1
    db env_boom-rum_env+1
    db env_hit-rum_env+1
    db env_death-rum_env+1

;; A = event (A8 X8). Starts its pulse unless suppressed or a same/higher-rank pulse runs.
rum_start:
    pha
    jsr rum_check
    beq +
    jsr rum_init
+   lda.l !PAUSE
    bmi .drop
    lda.l !DEMO
    bne .drop
if defined("RUMBLE_ROW")
    lda.l !RUM_OFF
    cmp #$01
    beq .drop               ; muted by the options row: no new pulse
endif
    lda.l !R_CD
    beq +
    lda #!RUM_CDN           ; still firing during the cooldown: keep it up
    sta.l !R_CD
    bra .drop
+   lda.l !R_POS
    beq .take
    pla
    pha
    cmp.l !R_RANK
    beq .drop
    bcc .drop
.take:
    pla
    sta.l !R_RANK
    sta.l !R_EV
    tax
    lda.l env_start,x
    sta.l !R_POS
    tax
    lda.l rum_env,x         ; frames of the first pair
    sta.l !R_LEFT
    lda.l !R_CNT
    inc
    sta.l !R_CNT
    rts
.drop:
    pla
    rts

;; Frame step (NMI). A8 X8.
rum_tick:
    jsr rum_check
    beq +
    jmp rum_init
+   lda.l !R_TICK
    inc
    sta.l !R_TICK
    lda.l !R_ACC            ; bucket leak
    beq +
    dec
    sta.l !R_ACC
+   lda.l !R_CD
    beq +
    dec
    sta.l !R_CD
+   lda.l !PAUSE            ; paused: cancel, finish with off packets
if defined("RUMBLE_ROW")
    bpl +                   ; (out of short-branch range with the mute check below)
    jmp .idle
+
else
    bmi .idle
endif
if defined("RUMBLE_ROW")
    lda.l !RUM_OFF          ; muted by the options row: same as paused (a pulse running when the row is switched
    cmp #$01                ; OFF is cancelled and the two off packets go out; otherwise nothing is ever written)
    beq .idle
endif
    lda.l !DEMO             ; attract/demo: same, and remember for a one-frame flush
    bne .demo
    lda.l !R_DEMO
    bne .demo_leave
    lda.l !R_POS
    beq .idle
    tax
    lda.l !R_LEFT
    bne +
    inx                     ; pair done: next pair
    inx
    txa
    sta.l !R_POS
    lda.l rum_env,x
    sta.l !R_LEFT
+   lda.l rum_env-1,x
    beq .idle               ; envelope finished
    pha
    lda.l !R_ON             ; hard cap on continuous rumble
    inc
    sta.l !R_ON
    cmp #!RUM_CAP
    bcs .trip_pull
    lda.l !R_ACC            ; leaky bucket
    clc
    adc #2
    cmp #!RUM_ACC
    bcs .trip_pull
    sta.l !R_ACC
    lda.l !R_LEFT
    dec
    sta.l !R_LEFT
    pla
    jsr rum_limit
    jsr send_pkt
    lda #2
    sta.l !R_OFF
    rts
.trip_pull:
    pla
    lda #0
    sta.l !R_ACC
    lda #!RUM_CDN
    sta.l !R_CD
    bra .idle
.demo:
    lda #1
    sta.l !R_DEMO
    bra .idle
.demo_leave:
    lda #0
    sta.l !R_DEMO
    ; fall through: this frame still cancels and sends off packets
.idle:
    lda #0
    sta.l !R_ON
    sta.l !R_POS
    sta.l !R_RANK
    lda.l !R_OFF
    beq .done
    cmp #3
    bcs .bad_off
    dec
    sta.l !R_OFF
    lda #0
    jmp send_pkt
.bad_off:
    lda #0
    sta.l !R_OFF
.done:
    rts

;; Level shaping (Trinea DX lesson on SNES Jr RumbleShock): floor strong 8 / weak 6 for any non-zero level so the
;; motor breaks stall, cap strong 12 / weak 10.
!RUM_MAXS = $C0
!RUM_MAXW = $0A
!RUM_MINS = $80
!RUM_MINW = $06
rum_limit:                  ; A = $SW (non-zero) -> floored/capped
    pha
    and #$0F
    cmp #!RUM_MAXW+1
    bcc +
    lda #!RUM_MAXW
+   cmp #!RUM_MINW
    bcs +
    lda #!RUM_MINW
+   sta.l !R_TMP
    pla
    and #$F0
    cmp #!RUM_MAXS+$10
    bcc +
    lda #!RUM_MAXS
+   cmp #!RUM_MINS
    bcs +
    lda #!RUM_MINS
+   ora.l !R_TMP
    rts

;; A = level. Waits for auto-joypad, re-latches, clocks the 16 pad bits, then sends $72 + level.
send_pkt:
    sta.l !R_LAST
    pha
    lda.l $00006A           ; lag-frame NMI path ($6A != 0) arrives before the auto-read may have started:
    beq +                   ; wait (bounded) for it to start, then for it to end
    ldx #$40
-   lda.l !HVBJOY
    lsr
    bcs +
    dex
    bne -
+
-   lda.l !HVBJOY           ; never clock $4016 while auto-joypad is reading
    lsr
    bcs -
    lda #$01
    sta.l !JOY0
    nop
    nop
    lda #$00
    sta.l !JOY0
    nop
    nop
    ldy #16
-   lda.l !JOY0
    dey
    bne -
    lda #$72
    jsr send8
    pla
    jsr send8
    lda #$FF
    sta.l !WRIO
    rts
send8:                      ; MSB first; WRIO bit 7 always 1
    ldy #8
-   asl
    tax
    lda #$80
    bcc +
    lda #$C0
+   sta.l !WRIO
    lda.l !JOY0             ; clock one bit
    txa
    dey
    bne -
    rts

rum_code_end:
    assert rum_code_end <= $8A0000, "rumble code overflows bank 09"
print "rumble code: $89FD40-", hex(rum_code_end)
