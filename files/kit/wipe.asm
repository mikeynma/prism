; wipe.asm: the screen wiped out, or in, by a rainbow on the diagonal.
; PRISM codekit, https://mikeynma.github.io/prism/
; Copyright (c) 2026 mikeynma. MIT licence (see LICENSE): use it, change it, share it, keep
; this notice.
;
; From: games/prism/kernel.asm wipeStep kReveal
;
; Why: a wipe hides the join between two parts of a demo, and the next part can be loading or
; unpacking underneath.
;
; How: only the attributes change. A front eight cells deep moves right a column a frame,
; each row one column behind the row above, so it's a diagonal. Its eight colours are bright
; ink on the same bright paper, white to blue, so what's underneath vanishes as it passes.
; Going out, the eighth is black. Coming in, it's the cell's own colour, from a copy made
; before the wipe began. The border goes with it.
;
; A step takes up to 21,000 T, less at either end, so call it from an interrupt or a frame
; loop, whichever suits; it needn't be in step with anything. WP_FRAMES steps are a wipe.
;
; Uses $5B00-$5DFF for the copy of the colours: 3 pages on from the attributes themselves.
; That's the ROM's printer buffer and system variables, so not alongside BASIC.

WP_FRAMES   EQU 32 + 23 + 8         ; 63: 1.26 seconds

; Start a wipe to black. Clobbers AF, HL.
wp_out:
    ld hl, wp_ramp_out
    jr wp_start

; Start a wipe in. Draw the screen first, colours and all, with bank 7's screen shown and
; black; call this, which keeps the colours and blacks them; then show bank 5's. Clobbers AF,
; BC, DE, HL.
wp_in:
    ld hl, $5800
    ld de, $5B00
    ld bc, 768
    ldir
    ld hl, $5800
    ld de, $5801
    ld bc, 767
    ld (hl), 0
    ldir
    ld hl, wp_ramp_in
wp_start:
    ld (wp_step.ramp + 1), hl
    xor a
    ld (wp_at), a
    ret

; A frame of the wipe. Out: carry while there's more to come. Clobbers AF, BC, DE, HL.
wp_step:
    ld a, (wp_at)
    cp WP_FRAMES
    ret nc
    inc a
    ld (wp_at), a
    dec a
    ld (.front + 1), a
    rrca                            ; the border: a colour every 8 frames
    rrca
    rrca
    and 7
    ld e, a
    ld d, 0
    ld hl, (.ramp + 1)
    add hl, de
    ld a, (hl)
    and 7
    cp 7                            ; (white all round would be a flash: black)
    jr nz, .border
    xor a
.border:
    out ($FE), a
    ld d, 0                         ; the row
.row:
    push de
.front:
    ld a, 0                         ; the front's column on this row
    sub d
    ld c, a
    ld a, d                         ; the row's address: $5800 + row x 32
    rrca
    rrca
    rrca
    ld e, a
    and 3
    or $58
    ld d, a
    ld a, e
    and $E0
    ld (.left + 1), a
.ramp:
    ld hl, wp_ramp_out
    ld b, 8
.cell:
    ld a, c
    cp 32
    jr nc, .skip                    ; off either side
.left:
    or 0
    ld e, a
    ld a, (hl)
    cp $FF
    jr nz, .put
    push hl                         ; its own colour, from the copy
    ld h, d
    ld l, e
    inc h
    inc h
    inc h
    ld a, (hl)
    pop hl
.put:
    ld (de), a
.skip:
    inc hl
    dec c
    djnz .cell
    pop de
    inc d
    ld a, d
    cp 24
    jr nz, .row
    ld a, (wp_at)
    cp WP_FRAMES
    ret c
    xor a
    out ($FE), a                    ; done: no carry
    ret

wp_at:      DB WP_FRAMES
wp_ramp_out: DB $7F, $76, $6D, $64, $5B, $52, $49, $00
wp_ramp_in: DB $49, $52, $5B, $64, $6D, $76, $7F, $FF   ; $FF: the cell's own
