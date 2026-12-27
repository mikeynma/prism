; rollup.asm: text rolling up the whole height of the screen, a pixel a frame, 24 columns wide.
; PRISM codekit, https://mikeynma.github.io/prism/
; Copyright (c) 2026 mikeynma. MIT licence (see LICENSE): use it, change it, share it, keep
; this notice.
;
; From: games/prism/end.asm, games/prism/end.js
;
; Why: 192 lines of 24 bytes is 4,608 bytes to move every frame. LDIR would take 96,000 T of
; the 70,908 there are.
;
; How: the pixels are kept inside code. A line of the screen is a slot: LD SP,where, then
; four times LD DE,nn / LD BC,nn / LD HL,nn / PUSH DE / PUSH BC / PUSH HL, with the 24 bytes
; in the operands: 262 T. Moving a line up doesn't touch its pixels at all, only the address
; in its LD SP. The slots are a ring: each frame the top line's slot becomes the bottom
; line's, with new pixels. So a step up is 192 addresses and one line of 24 bytes.
;
; And it doesn't tear. The bottom RU_BELOW lines are written in the top border, before the
; beam gets anywhere near them, and the rest from the top down just behind the beam, which is
; faster. The beam always meets a whole picture: this frame's bottom lines are written a step
; behind, to match the top ones, which it drew before they were changed.
;
; No beam_sync needed: nothing here has to be on time to the T-state. PRISM's has copper bars
; in the borders as well, so there the bottom lines are moved by fixed-time code instead.
;
; Uses the stack pointer (interrupts off) and 11.3K, in memory the ULA doesn't hold up.
; Self-modifying. DEFINE before the INCLUDE, to change them:
;   RU_COL    the first of the 24 columns, 0-8 (default 4)
;   RU_BELOW  how many lines are written in the top border (default 44)

    IFNDEF RU_COL
    DEFINE RU_COL 4
    ENDIF
    IFNDEF RU_BELOW
    DEFINE RU_BELOW 44
    ENDIF

RU_SLOT     EQU 51                  ; bytes a slot

; The places the lines go, and every slot. The ring is blank as it's assembled. Call it once,
; interrupts off. Clobbers AF, BC, DE, HL.
ru_init:
    ld de, ru_places                ; each line's address, just past its last column, twice over
    ld a, 2
.twice:
    push af
    ld hl, $4000 + RU_COL + 24
    ld b, 192
.line:
    ld a, l
    ld (de), a
    inc de
    ld a, h
    ld (de), a
    inc de
    inc h                           ; the line below
    ld a, h
    and 7
    jr nz, .next
    ld a, l
    add a, 32
    ld l, a
    jr c, .next
    ld a, h
    sub 8
    ld h, a
.next:
    djnz .line
    pop af
    dec a
    jr nz, .twice
    call ru_step.now
    ld hl, (ru_top)                 ; the first frame's way out, at the top line's slot
    ld de, ru_out1
    jr ru_jump

; A frame of it. Call it straight after the HALT, interrupts off, every frame; then
; ru_put the next line. It comes back at T 61,850: 9,000 T
; are left, 1,250 of them ru_put's. Clobbers AF, BC, DE, HL.
ru_frame:
    ld (ru_sp + 1), sp
    ld hl, (ru_split)               ; the bottom lines, a step behind
    jp (hl)
ru_out1:
    ld sp, (ru_sp + 1)              ; (it was on the screen)
    ld hl, (ru_top)                 ; the top line's slot is a line again,
    ld (hl), $31
    ld (ru_new), hl                 ; and will be the bottom one's
    call ru_step                    ; every line up one
    ld hl, (ru_split)               ; the way out: where the bottom lines start
    ld de, ru_out2
    call ru_jump
    ld hl, (ru_top)                 ; the top lines, behind the beam
    jp (hl)
ru_out2:
ru_sp:
    ld sp, 0
    ld hl, (ru_split)               ; that slot is a line again
    ld (hl), $31
    inc hl
    ld de, (ru_places + (192 - RU_BELOW) * 2)
    ld (hl), e
    inc hl
    ld (hl), d
    ld hl, (ru_top)
    ld de, ru_out1
    ; fall through: the way out for the next frame

; HL = a slot: JP DE instead of its LD SP.
ru_jump:
    ld (hl), $C3
    inc hl
    ld (hl), e
    inc hl
    ld (hl), d
    ret

; The bottom line's 24 pixel bytes, from HL. It's seen next frame. 1,238 T. Clobbers
; AF, BC, DE, HL.
ru_put:
    ld de, 23
    add hl, de
    ex de, hl                       ; DE = its last byte; PUSH goes from the right
    ld hl, (ru_new)
    ld bc, 5
    add hl, bc                      ; HL = the first operand's high byte
    ld b, 4
.three:
    ld c, 3
.pair:
    ld a, (de)
    dec de
    ld (hl), a
    dec hl
    ld a, (de)
    dec de
    ld (hl), a
    inc hl
    inc hl
    inc hl
    inc hl
    dec c
    jr nz, .pair
    inc hl                          ; over the PUSHes
    inc hl
    inc hl
    djnz .three
    ret

; Every line up one: the pointers, then all 192 LD SPs. 5,400 T.
ru_step:
    ld hl, (ru_split)
    call .on
    ld (ru_split), hl
    ld hl, (ru_top)
    call .on
    ld (ru_top), hl
    ld hl, (ru_place)               ; slot 0's line goes up one too
    dec hl
    dec hl
    ld de, ru_places
    or a
    sbc hl, de
    add hl, de
    jr nc, .same
    ld hl, ru_places + 191 * 2
.same:
    ld (ru_place), hl
.now:
    ld (.back + 1), sp
    ld sp, (ru_place)
    DUP 192, slot
    pop hl
    ld (ru_ring + slot * RU_SLOT + 1), hl
    EDUP
.back:
    ld sp, 0
    ret
.on:                                ; HL = the slot after HL
    ld de, RU_SLOT
    add hl, de
    ld de, ru_ring + 192 * RU_SLOT
    or a
    sbc hl, de
    add hl, de
    ret c
    ld hl, ru_ring
    ret

ru_top:     DW ru_ring              ; the top line's slot
ru_split:   DW ru_ring + (192 - RU_BELOW) * RU_SLOT     ; the first of the bottom lines'
ru_new:     DW ru_ring              ; the slot ru_put fills
ru_place:   DW ru_places            ; slot 0's place
ru_places:  DS 192 * 2 * 2

ru_ring:
    DUP 192
    ld sp, 0
    DUP 4
    ld de, 0
    ld bc, 0
    ld hl, 0
    push de
    push bc
    push hl
    EDUP
    EDUP
    jp ru_ring
