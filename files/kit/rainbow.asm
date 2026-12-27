; rainbow.asm: a colour on every pixel line, 24 columns wide, border and all.
; PRISM codekit, https://mikeynma.github.io/prism/
; Copyright (c) 2026 mikeynma. MIT licence (see LICENSE): use it, change it, share it, keep
; this notice.
;
; From: games/prism/prism_race.asm
;
; Why: the ULA has one attribute for each 8 x 8 cell, but it reads it again for every one of
; the cell's eight pixel lines. Change it between two lines and they have different colours.
;
; How: one line is 228 T. The quickest way to write 24 cells is the stack: the colour in H and
; L, and twelve PUSHes. While the ULA draws the paper it holds each PUSH up to about 16 T, so
; the line is split: the left 12 columns are written behind the beam, as it moves off them,
; and the right 12 just ahead of it as it comes round again. The border's OUT goes between,
; in the blank. Every line's code is the same length to the T-state, so it never drifts.
; 32 columns would need about 260 T: that's why the band is 24 wide, columns 4 to 27.
;
; It takes the whole CPU for the lines it colours. Colours are ink on black paper (0-7, and
; +64 for BRIGHT); the border shows the ink.
;
; Needs delay.asm and beam.asm. Uses the stack pointer: interrupts off. Self-modifying.
; DEFINE before the INCLUDE, to change them:
;   RB_TOP    the first line, 0-191 (default 64)
;   RB_LINES  how many (default 64); 30 bytes of code each, and 8 more in rb_colours
;   RB_USED   the T your own code takes between beam_sync's return and CALL rb_show (0)

    IFNDEF RB_TOP
    DEFINE RB_TOP 64
    ENDIF
    IFNDEF RB_LINES
    DEFINE RB_LINES 64
    ENDIF
    IFNDEF RB_USED
    DEFINE RB_USED 0
    ENDIF
    ASSERT (RB_TOP) + (RB_LINES) <= 192

RB_START    EQU BEAM_PIXEL + (RB_TOP) * BEAM_LINE - 161   ; the first line's code starts here
RB_STRIDE   EQU 30              ; bytes a line

; The band. Call it straight after beam_sync (or after RB_USED T of your own). It comes back
; as the line under the band begins, the border black. Clobbers AF, BC, HL.
rb_show:
    ld (rb_sp + 1), sp
    WAIT_T RB_START - BEAM_T0 - 17 - 20 - 10 - (RB_USED)  ; 17 the CALL, 20 and 10 the LDs either side
    ld bc, $00FE
rb_race:
    DUP RB_LINES, line
    ld hl, 0                    ; the colour, twice: rb_colours writes it
    ld sp, $5800 + ((RB_TOP + line) / 8) * 32 + 16
    DUP 6
    push hl                     ; columns 15 down to 4, behind the beam
    EDUP
    out (c), h                  ; the border
    ld sp, $5800 + ((RB_TOP + line) / 8) * 32 + 28
    DUP 6
    push hl                     ; columns 27 down to 16, ahead of it
    EDUP
    DELAY 29                    ; 228 T in all, held up and all
    EDUP
    ASSERT $ - rb_race == (RB_LINES) * RB_STRIDE
    DELAY 89                    ; to the next blank
    xor a
    out ($FE), a
rb_sp:
    ld sp, 0
    ret

; HL = RB_LINES colours: the next frame's. Call it after rb_show (39 T a line). Clobbers AF, HL.
rb_colours:
    DUP RB_LINES, line
    ld a, (hl)
    inc hl
    ld (rb_race + line * RB_STRIDE + 1), a
    ld (rb_race + line * RB_STRIDE + 2), a
    EDUP
    ret
