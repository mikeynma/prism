; woven.asm: a 64 x 48 canvas in mixed colours, with the flicker woven away.
; PRISM codekit, https://mikeynma.github.io/prism/
; Copyright (c) 2026 mikeynma. MIT licence (see LICENSE): use it, change it, share it, keep
; this notice.
;
; From: games/prism/plasma.js, games/prism/plasma.asm
;
; Why: show one colour in one frame and another in the next, and the eye mixes them:
; "gigascreen". Flip the whole picture that way and it flickers, because the whole screen
; gets brighter and darker together. Here the two are woven: in any one frame the blocks
; take turns like a chessboard, so beside every block showing its first colour is one
; showing its second, and the brightness of the screen as a whole holds still.
;
; How: every byte of both screens' pixels is %11110000 and never changes, so a cell's ink is
; one block and its paper the next. Every four lines the shown screen changes (port $7FFD, in
; the blank), so rows of blocks come from bank 5 and bank 7 by turns and an attribute is only
; 8 x 4 pixels. The blocks' colours sit in the operands of LD DE,nn / PUSH DE, the quickest
; way there is to fill memory: a set of them for each of the two frames.
;
; A mixed colour is a byte: bits 0-2 its first colour, bits 3-5 its second. A cell is BRIGHT
; in one frame and plain in the next: on even columns the first colour is the BRIGHT one, on
; odd columns the second. Two colours of much the same brightness flicker least (red with
; green, not black with white).
;
; Needs delay.asm and beam.asm. Uses both screens, the stack pointer (interrupts off) and
; 7.2K. Self-modifying. The paper's 192 lines are all spent waiting: for more time, put your
; own code of exactly WV_WORK T in place of a row's WAIT_T (plasma.asm does just that).

WV_WORK     EQU 912 - 29            ; the T a row of blocks has to spare
WV_START    EQU BEAM_PIXEL - 89     ; the first row's OUT to $7FFD
WV_SET_T    EQU 10 + 384 * 21 + 4

; Both screens' pixels made and their colours black. Clobbers AF, BC, DE, HL. Leaves bank 0
; paged in and bank 5's screen shown.
wv_init:
    ld a, $17                       ; bank 7 at $C000
    ld bc, $7FFD
    out (c), a
    ld hl, $C000
    call .fill
    ld a, $10
    ld bc, $7FFD
    out (c), a
    ld hl, $4000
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

; A block: B = x (0-63), C = y (0-47), A = its mixed colour. Clobbers AF, DE, HL. About 500 T.
wv_plot:
    ld d, a
    and 7                           ; E: the two colours the other way round
    rlca
    rlca
    rlca
    ld e, a
    ld a, d
    rrca
    rrca
    rrca
    and 7
    or e
    ld e, a
    ld a, $F8                       ; an even column is the cell's ink,
    bit 0, b
    jr z, .mask
    ld a, $C7                       ; an odd one its paper
.mask:
    ld (.keep1 + 1), a
    ld (.keep2 + 1), a
    cpl
    ld l, a
    and d
    ld (.put1 + 1), a
    ld a, l
    and e
    ld (.put2 + 1), a
    ld a, c                         ; HL = the cell in its bank: y / 2 x 32 + x / 2
    and $FE
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, b
    srl a
    or l
    cpl                             ; and from the end, as PUSH goes: 767 - it
    ld l, a
    ld a, 2
    sub h
    ld h, a
    ld a, l                         ; its byte in the set: 4 a pair, the odd cell the high byte
    and 1
    xor 1
    ld e, a
    ld d, 0
    res 0, l
    add hl, hl
    add hl, de
    push hl
    ld de, wv_even0 + 4             ; the BRIGHT frame's
    bit 0, c
    jr z, .set1
    ld de, wv_odd1 + 4
.set1:
    add hl, de
    ld a, (hl)
.keep1:
    and 0
.put1:
    or 0
    ld (hl), a
    pop hl
    ld de, wv_even1 + 4             ; the plain frame's
    bit 0, c
    jr z, .set2
    ld de, wv_odd0 + 4
.set2:
    add hl, de
    ld a, (hl)
.keep2:
    and 0
.put2:
    or 0
    ld (hl), a
    ret

; A frame of it. Call it straight after beam_sync, every frame. It comes back at T 66,330:
; 4,500 T are left, time for nine blocks. Clobbers AF, BC, DE, HL.
wv_frame:
    ld (.sp + 1), sp
    ld a, $17                       ; the odd rows into bank 7, before the beam comes
    ld bc, $7FFD
    out (c), a
    ld hl, .shown
.odd:
    jp wv_odd0
.shown:
    WAIT_T WV_START - 17 - BEAM_T0 - 17 - 20 - 29 - 10 - 10 - WV_SET_T
    DUP 48, row
    ld a, $10 + ((row & 1) << 3)    ; bank 5's screen, or bank 7's
    ld bc, $7FFD
    out (c), a
    WAIT_T WV_WORK
    EDUP
    ld a, $10
    ld bc, $7FFD
    out (c), a
    ld hl, .done                    ; the even rows into bank 5, once the beam has gone
.even:
    jp wv_even1
.done:
.sp:
    ld sp, 0
    ld hl, (.odd + 1)               ; the other set of each next time
    ld de, (wv_other)
    ld (.odd + 1), de
    ld (wv_other), hl
    ld hl, (.even + 1)
    ld de, (wv_other + 2)
    ld (.even + 1), de
    ld (wv_other + 2), hl
    ret
wv_other:   DW wv_odd1, wv_even0

; The sets: the even rows of blocks (bank 5) and the odd (bank 7), in each of the two frames.
    MACRO WV_SET top, colours
    ld sp, top
    DUP 384
    ld de, colours
    push de
    EDUP
    jp (hl)
    ENDM
wv_even0:   WV_SET $5B00, $4040     ; (a BRIGHT row's cells)
wv_odd0:    WV_SET $DB00, $0000
wv_even1:   WV_SET $5B00, $0000
wv_odd1:    WV_SET $DB00, $4040
