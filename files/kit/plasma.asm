; plasma.asm: a full-screen plasma, 64 x 48 blocks in mixed colours, new every frame.
; PRISM codekit, https://mikeynma.github.io/prism/
; Copyright (c) 2026 mikeynma. MIT licence (see LICENSE): use it, change it, share it, keep
; this notice.
;
; From: games/prism/plasma.asm, games/prism/plasma.js
;
; Why: 3,072 blocks, 50 times a second, is 23 T a block if nothing else happens at all.
; There's no time to work a block out, only to look it up.
;
; How: woven.asm says how the screen works. The picture is ring[F[x + s] + o]: F is a wave
; across, made once; s slides each row along it and o turns each row round a ring of 32 mixed
; colours, and both change every frame. A byte of F is two blocks: the first's place (5 bits)
; and how much further on the second's is (3 bits, -4 to 3). There's a 256-byte table for
; each o that turns such a byte straight into an attribute, one set for BRIGHT rows and one
; for plain. So while the beam draws a row, POP BC takes four blocks, two look-ups make two
; attributes, and LD (nn),DE writes them into the code that PUSHes them next frame: 26 T a
; cell, 32 cells and the screen's change in a row's 912 T exactly.
;
; PRISM's also changes F's wave slowly (96 pictures of it, made beforehand) and changes from
; one ring to another a row at a time.
;
; Needs delay.asm and beam.asm. Uses both screens, bank 0 whole, the stack pointer
; (interrupts off) and 13.2K in bank 2. Self-modifying. To change its movement, change the
; steps and speeds below; its colours are pl_init's.

PL_S1       EQU 1                   ; how far apart two rows are in s's two waves
PL_S2       EQU 2
PL_VS1      EQU 330                 ; and how far they move a frame, in 256ths
PL_VS2      EQU -210
PL_VO1      EQU -300                ; the same for o's
PL_VO2      EQU 190
PL_VRING    EQU 60                  ; and the whole ring's turn

PL_START    EQU BEAM_PIXEL - 137    ; the first row's code
PL_ROW      EQU 164                 ; bytes of code a row
PL_BLAST_T  EQU 10 + 384 * 21
PL_TURNS_T  EQU 13 + 8 + 13 + 4 + 7 + 13 + 4 + 4 + 13 + 12 + 7 + 7 + 4 + 7 + 4 + 48 * (7 + 7 + 4 + 7 + 8 + 7 + 4 + 13 + 12) + 10
PL_SWAYS_T  EQU 13 + 7 + 4 + 7 + 13 + 7 + 4 + 4 + 24 * (31 + 15 + 15) + 10

; The PUSHes that fill a bank's 768 cells, from the last back. Row r's pair p (0-15, left to
; right) is the operand at pl_even or pl_odd + (383 - (r >> 1) * 16 - p) * 4 + 1.
    MACRO PL_BLAST top
    ld sp, top
    DUP 384
    ld de, 0
    push de
    EDUP
    ENDM

    MACRO PL_SWAYS first
    ld a, (pl_at + 1)
    add a, (first * PL_S1) & 255
    ld l, a
    ld h, pl_sine >> 8
    ld a, (pl_at + 5)
    add a, (first * PL_S2) & 255
    ld e, a
    ld d, h
    DUP 24, row
    ld a, (de)
    add a, (hl)
    rrca
    ld (pl_race + (first + row) * PL_ROW + 3), a
    ld a, l
    add a, PL_S1
    ld l, a
    ld a, e
    add a, PL_S2
    ld e, a
    EDUP
    ENDM

; HL = a ring of 32 mixed colours (woven.asm says what those are). Makes the screens, F and
; the tables in bank 0, in about half a second. Clobbers everything but IX, IY. Leaves bank 0
; paged in: it must stay in at $C000 while pl_frame runs.
pl_init:
    push hl
    ld a, $17
    ld bc, $7FFD
    out (c), a
    ld hl, $C000
    call .fill
    ld a, $10
    ld bc, $7FFD
    out (c), a
    ld hl, $4000
    call .fill
    pop hl
    ld de, pl_ring                  ; the ring twice over and a little more, from 4 before it
    push hl
    ld bc, 28
    add hl, bc
    ld c, 4
    ldir
    pop hl
    ld a, 3
.again:
    push hl
    ld bc, 32
    ldir
    pop hl
    dec a
    jr nz, .again
    ld hl, pl_f                     ; F, in pairs from the even blocks, then from the odd
    ld c, 0
    call .halves
    ld c, 1
    call .halves
    ld de, $C000                    ; the tables: 32 for BRIGHT rows,
    ld a, $40
    call .half
    ld hl, pl_ring                  ; then, each colour's two swapped over, 32 for plain ones
    ld b, 100
.swap:
    ld a, (hl)
    and 7
    rlca
    rlca
    rlca
    ld c, a
    ld a, (hl)
    rrca
    rrca
    rrca
    and 7
    or c
    ld (hl), a
    inc hl
    djnz .swap
    xor a
    call .half
    jp pl_sways0                    ; the first frame's rows

.fill:
    ld d, h
    ld e, l
    inc de
    ld bc, 6144
    ld (hl), %11110000
    ldir
    ld bc, 767
    ld (hl), 0
    ldir
    ret
.halves:
    ld b, 128
.pair:
    call .wave
    ld d, a
    inc c
    call .wave
    inc c
    sub d
    add a, 4
    ld e, a
    ld a, d
    add a, a
    add a, a
    add a, a
    or e
    ld (hl), a
    inc hl
    djnz .pair
    ret
.wave:                              ; A = F at block C, 0-31: two sines. Keeps the rest
    push hl
    push de
    ld h, pl_sine >> 8
    ld a, c
    add a, a
    add a, a
    ld l, a                         ; 4 waves across 256 blocks
    ld e, (hl)
    add a, a
    sub c                           ; and 7
    add a, 64
    ld l, a
    ld a, (hl)
    add a, e
    rrca
    rrca
    and 31
    pop de
    pop hl
    ret
.half:                              ; 32 tables of 256 from DE; A = $40 for BRIGHT
    ld (.bright + 1), a
    ld b, 0                         ; o
.table:
    ld c, 0                         ; F's byte: place x 8 + step + 4
.byte:
    ld a, c
    rrca
    rrca
    rrca
    and 31
    add a, b
    add a, 4
    ld l, a
    ld h, pl_ring >> 8
    ld a, (hl)
    and 7
    push af                         ; the ink: the first block's first colour
    ld a, c
    and 7
    add a, l
    sub 4
    ld l, a
    ld a, (hl)
    and $38
    ld l, a                         ; the paper: the second's second
    pop af
    or l
.bright:
    or $40
    ld (de), a
    inc de
    inc c
    jr nz, .byte
    inc b
    ld a, b
    cp 32
    jr nz, .table
    ret

; A frame of it. Call it straight after beam_sync, every frame. It comes back at
; T 68,081: 2,800 T are left, enough for ay_player.asm. Clobbers AF, BC, DE, HL, IX.
pl_frame:
    ld (pl_sp + 1), sp
    ld a, $17                       ; the odd rows into bank 7, looked up last frame
    ld bc, $7FFD
    out (c), a
    PL_BLAST $DB00
pl_odd      EQU $ - 384 * 4
    ld sp, (pl_sp + 1)
    ld a, $10
    ld bc, $7FFD
    out (c), a
    call pl_turns                   ; each row's o, and half the rows' s
    call pl_sways1
    WAIT_T PL_START - BEAM_T0 - 17 - 20 - 29 - PL_BLAST_T - 20 - 29 - 17 - PL_TURNS_T - 17 - PL_SWAYS_T

pl_race:                            ; the paper: 48 rows of exactly 912 T
    DUP 48, row
    ld h, $C0                       ; its table: pl_turns writes this
    ld sp, pl_f                     ; where in F it starts: pl_sways writes the low byte
    pop de
    ld l, e
    ld a, $10 + ((row & 1) << 3)    ; show bank 5's screen, or bank 7's
    ld bc, $7FFD
    out (c), a
    ld e, (hl)
    ld a, e
    out ($FE), a                    ; the border: the first block's colour
    ld l, d
    ld d, (hl)
    ld (pl_even + (row & 1) * (pl_odd - pl_even) + (383 - (row >> 1) * 16) * 4 + 1), de
    DUP 15, nr
    pop bc                          ; four blocks of F
    ld l, c
    ld e, (hl)                      ; two and two looked up
    ld l, b
    ld d, (hl)
    ld (pl_even + (row & 1) * (pl_odd - pl_even) + (382 - (row >> 1) * 16 - nr) * 4 + 1), de ; into the PUSHes
    EDUP
    DELAY 19
    EDUP
    ASSERT $ - pl_race == 48 * PL_ROW

    DELAY 74                        ; the last line first
    xor a
    out ($FE), a
    ld a, $10
    ld bc, $7FFD
    out (c), a
    PL_BLAST $5B00                  ; the even rows into bank 5, once the beam has gone
pl_even     EQU $ - 384 * 4
pl_sp:
    ld sp, 0
    ld hl, pl_phase
    inc (hl)
    DUP 5, wave                     ; the waves move on
    ld hl, (pl_at + wave * 4)
    ld de, (pl_at + wave * 4 + 2)
    add hl, de
    ld (pl_at + wave * 4), hl
    EDUP
    ; fall through: half the next frame's s

; Each row's s, 0-126, into its LD SP: an F byte is two blocks, so s's low bit picks the copy.
pl_sways0:
    PL_SWAYS 0
    ret
pl_sways1:
    PL_SWAYS 24
    ret

; Each row's o into its LD H, as a page: $C0 + o for a BRIGHT row, $E0 + o for a plain one.
pl_turns:
    ld a, (pl_at + 17)
    ld ixl, a
    ld a, (pl_at + 9)
    ld l, a
    ld h, pl_sine >> 8
    ld a, (pl_at + 13)
    ld e, a
    ld d, h
    ld a, (pl_phase)                ; BRIGHT rows and plain change places every frame
    rrca
    rrca
    rrca
    and $20
    or $C0
    ld b, a
    xor $20
    ld c, a
    DUP 48, row
    ld a, (de)
    add a, (hl)
    rrca
    and $3F
    add a, ixl
    and 31
    IF row & 1
    or c
    ELSE
    or b
    ENDIF
    ld (pl_race + row * PL_ROW + 1), a
    inc l
    inc l
    inc e
    EDUP
    ret

; Where each wave is (8.8) and how far it moves: s's two, o's two, the ring.
pl_at:      DW 0, PL_VS1, 0, PL_VS2 & $FFFF, 0, PL_VO1 & $FFFF, 0, PL_VO2, 0, PL_VRING
pl_phase:   DB 0

    ALIGN 256
pl_sine:                            ; 32 + 31.5 sin: 0-63, by Bhaskara's formula
    DUP 128, i
    DB 32 + (31 * 16 * i * (128 - i)) / (5 * 128 * 128 - 4 * i * (128 - i))
    EDUP
    DUP 128, i
    DB 32 - (32 * 16 * i * (128 - i)) / (5 * 128 * 128 - 4 * i * (128 - i))
    EDUP
pl_f:       DS 256
pl_ring:    DS 100
