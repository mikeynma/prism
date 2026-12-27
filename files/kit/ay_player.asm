; ay_player.asm: a tune on the AY, a frame at a time, under 1,400 T.
; PRISM codekit, https://mikeynma.github.io/prism/
; Copyright (c) 2026 mikeynma. MIT licence (see LICENSE): use it, change it, share it, keep
; this notice.
;
; From: games/prism/kernel.asm kMusic
;
; Why: a tracker's player works its notes out as it goes, and takes a different time, often a
; long one, every frame. A demo that counts T-states can't spare that. So work everything out
; beforehand and keep only what changes: this just writes registers.
;
; How: the stream has a word for each frame, then a byte for each bit set in it, lowest
; first: bit r (0-13) means register r changes. Bit 15 alone is the end, and it goes back to
; the start. tools/ay_pack.py makes one from a plain list of 14 registers a frame, which most
; trackers and emulators can be made to give (a .psg file too).
;
; For any 128K machine. The stream can be anywhere that's paged in when ay_play is called.
; PRISM's is 63 seconds of three channels in under 11K.

; HL = the stream. Clobbers nothing else.
ay_init:
    ld (ay_play.again + 1), hl
    ld (ay_at), hl
    ret

; The next frame. Call it once a frame. Clobbers AF, BC, DE, HL.
ay_play:
    ld hl, (ay_at)
.frame:
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    bit 7, d
    jr z, .go
.again:
    ld hl, 0                        ; the end: round again
    jr .frame
.go:
    xor a                           ; the register
.next:
    srl d
    rr e
    jr nc, .same
    ld bc, $FFFD
    out (c), a
    ld b, $C0                       ; OUTI takes one off B before it writes: port $BFFD
    outi
.same:
    inc a
    cp 14
    jr nz, .next
    ld (ay_at), hl
    ret

; Silence. Clobbers AF, BC, DE.
ay_off:
    ld de, 8 * 256                  ; volumes 0
    ld a, 3
.channel:
    ld bc, $FFFD
    out (c), d
    ld b, $BF
    out (c), e
    inc d
    dec a
    jr nz, .channel
    ret

ay_at:      DW 0
