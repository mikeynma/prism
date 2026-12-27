; copperbars.asm: bars of colour in the top border, a colour a line.
; PRISM codekit, https://mikeynma.github.io/prism/
; Copyright (c) 2026 mikeynma. MIT licence (see LICENSE): use it, change it, share it, keep
; this notice.
;
; From: games/prism/art.js, games/prism/prism_copy.asm
;
; Why: the border is a port, and what it was last sent is what the beam draws. Send it a new
; colour every 228 T, in the blank between two lines, and each line has its own.
;
; How: cb_show is a loop of exactly 228 T. In the top border the ULA holds nothing up, so it
; can be a simple one. cb_clear and cb_bar draw the next frame's lines in a table: draw the
; furthest bar first and the nearest last, and they pass in front of one another.
;
; PRISM has no loop here. It moves 1,728 bytes of its scroller in that time, and the build
; puts an OUT between that code's instructions wherever 228 T have gone by. Do that when you
; need the time; start with this.
;
; Needs delay.asm and beam.asm. DEFINE before the INCLUDE, to change them:
;   CB_TOP    the first line, counted from the top of the frame (default 15: the first of
;             the 48 that most pictures show; the paper starts at 63)
;   CB_LINES  how many (default 48); CB_TOP + CB_LINES is 63 at the most
;   CB_USED   the T your own code takes between beam_sync's return and CALL cb_show (0)

    IFNDEF CB_TOP
    DEFINE CB_TOP 15
    ENDIF
    IFNDEF CB_LINES
    DEFINE CB_LINES 48
    ENDIF
    IFNDEF CB_USED
    DEFINE CB_USED 0
    ENDIF
    ASSERT (CB_TOP) + (CB_LINES) <= 63

CB_START    EQU (CB_TOP) * BEAM_LINE - 60 ; the first OUT: in the blank before its line
CB_T        EQU CB_START + (CB_LINES) * BEAM_LINE + 21 - BEAM_T0 - (CB_USED)
                                ; from CALL cb_show to the instruction after it: RB_USED, say

; The bars, from cb_table. Call it straight after beam_sync (or after CB_USED T of your own).
; Takes exactly CB_T T. Clobbers AF, BC, HL.
cb_show:
    WAIT_T CB_START - BEAM_T0 - (CB_USED) - 17 - 17 - 13
    ld hl, cb_table
    ld b, CB_LINES
.line:
    ld a, (hl)
    inc hl
    out ($FE), a                ; every 228 T
    DELAY BEAM_LINE - 37
    djnz .line
    DELAY 18                    ; (leaves A = 0) black again, in step
    out ($FE), a
    ret

; Every line black. Clobbers AF, B, HL.
cb_clear:
    ld hl, cb_table
    ld b, CB_LINES
    xor a
.clear:
    ld (hl), a
    inc hl
    djnz .clear
    ret

; A bar: A = its top line in the table, HL = its shades (CB_SHADES has four). It must fit:
; A + 7 is CB_LINES at the most. Clobbers AF, BC, DE, HL.
cb_bar:
    ld e, a
    ld d, 0
    push hl
    ld hl, cb_table
    add hl, de
    ex de, hl
    pop hl
    ld bc, 7
    ldir
    ret

; The border has eight colours and no BRIGHT, so a bar is shaded by hue: dark, lighter, white.
cb_blue:    DB 1, 1, 5, 7, 5, 1, 1
cb_red:     DB 2, 2, 6, 7, 6, 2, 2
cb_green:   DB 4, 4, 6, 7, 6, 4, 4
cb_magenta: DB 3, 3, 5, 7, 5, 3, 3

cb_table:   DS CB_LINES
