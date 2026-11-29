;-----------------------------------------------
; Routines form this file are adapted from the originals here:
; https://www.msx.org/forum/msx-talk/development/ascii-x-flashrom-cartridge?page=9

SAVE_GAME_SIZE: equ 1 + 16 + 4 + 2 + (RAM_to_zero_on_game_start_end - RAM_to_zero_on_game_start)
FLASH_ROUTINES_RAM_SIZE: equ flash_routines_RAM_end - flash_routines_RAM

SAVEGAME_CURRENT_AREA_ID_OFFSET: equ 1 + 16 + 4
SAVEGAME_CURRENT_ROOM_ID_OFFSET: equ 1 + 16 + 4 + 1

SAVEGAME_SEED_OFFSET: equ 1 + 16
SAVEGAME_TIME_OFFSET: equ 1 + 16 + 4 + 2 + (stats__time - RAM_to_zero_on_game_start)
SAVEGAME_PLAYER_HEALTH_OFFSET: equ 1 + 16 + 4 + 2 + (player_health - RAM_to_zero_on_game_start)
SAVEGAME_PLAYER_MAX_HEALTH_OFFSET: equ 1 + 16 + 4 + 2 + (player_max_health - RAM_to_zero_on_game_start)
SAVEGAME_PLAYER_COINS_OFFSET: equ 1 + 16 + 4 + 2 + (player_inventory_coins - RAM_to_zero_on_game_start)


;-----------------------------------------------
copy_flash_routines_to_RAM:
	ld hl, flash_routines_ROM
	ld de, flash_routines_RAM
	ld bc, FLASH_ROUTINES_RAM_SIZE
	ldir
	ret


;-----------------------------------------------
copy_savegames_to_RAM:
	push hl
	push de
	push bc
		ld hl, copy_savegames_to_RAM_internal
		ld c, SAVEGAME_WRITE_PAGE
		call call_hl_in_page_c_8000
	pop bc
	pop de
	pop hl
	ret

copy_savegames_to_RAM_internal:
	ld hl, #8000
	ld de, buffer_4096 + FLASH_ROUTINES_RAM_SIZE
	ld bc, 3 * SAVE_GAME_SIZE
	ldir
	ret


;-----------------------------------------------
; save game consists of (< 1024 bytes):
; - #ff / #00 -> empty / used: 1 byte
; - current_world__name: 16 bytes
; - current_world__seed: 4 bytes
; - current_area__id / current_room__id: 2 bytes
; - RAM_to_zero_on_game_start -> RAM_to_zero_on_game_start_end: 982 bytes
flash_save_game_to_slot:
	call copy_savegames_to_RAM
	call flash_prepare_save_game_data
	halt  ; so that no interrup arrives in metween PauseMusic and "di"
	call PauseMusic
	di  ; PauseMusic re-enables them, so, we need to put this after

		ld hl, #8000
		call flash_erase

		ld hl, buffer_4096 + FLASH_ROUTINES_RAM_SIZE
		ld de, #8000
		ld bc, 3 * SAVE_GAME_SIZE
		call flash_program
		push af  ; keep whether the call succeeded (no carry) or failed (carry)
			call ResumeMusic
		pop af
	ei
	ret


;-----------------------------------------------
; input:
; - de: pointer where to save the savegame data
flash_prepare_save_game_data:
	xor a
	ld (de), a
	inc de
	ld hl, current_world__name
	ld bc, 16
	ldir
	ld hl, current_world__seed
	ld bc, 4
	ldir
	ld hl, current_area__id
	ldi
	ld hl, current_room__id
	ldi
	ld hl, RAM_to_zero_on_game_start
	ld bc, RAM_to_zero_on_game_start_end - RAM_to_zero_on_game_start
	ldir
	ret


;-----------------------------------------------
flash_routines_ROM:
	org buffer_4096

flash_routines_RAM:


;-----------------------------------------------
flash_call_hl_in_savegamepage_8000_interrupts_off:
    ld a, (current_megarom_page_in_8000)  ; 3 bytes
    push af  ; 1 byte
        ld a, SAVEGAME_WRITE_PAGE  ; 1 byte
        ld (#7000), a  ; 3 bytes
        ld (current_megarom_page_in_8000), a  ; 3 bytes
        call jp_to_hl
    ex af, af'  ; preserve the return af of the function we called
        pop af  ; 1 byte
        ld (#7000), a  ; 3 bytes
        ld (current_megarom_page_in_8000), a  ; 3 bytes
    ex af, af'
    ret  ; 1 byte


;-----------------------------------------------
; Probes ASCII16-X vs. ASCII16 and checks S29GL064S / M29W640GB
; Autoselect IDs in the mapped save sector at 8000h.
;
; output:
; - Z = 1 (A = #00): supported writable Flash detected
;       (flash_mode) = #01 ASCII16-X, #02 ASCII16 / MFR / C2
; - NZ = 1 (A = #01): read-only or unsupported (safe fallback)
flash_detect:
	ld hl, flash_detect_internal
	jp flash_call_hl_in_savegamepage_8000_interrupts_off


;-----------------------------------------------
; input:
; - hl: source data
; - de: destination ptr
; - bc: data length
; output:
; - carry: error
flash_program:
	push hl
	pop ix
	ld hl, flash_program_internal
	jp flash_call_hl_in_savegamepage_8000_interrupts_off


;-----------------------------------------------
; input:
; - hl: address inside the sector we want to erase.
flash_erase:
	ex de, hl
	ld hl, flash_erase_internal
	jp flash_call_hl_in_savegamepage_8000_interrupts_off


; ;-----------------------------------------------
; ; input:
; ; - ix: source data
; ; - de: destination ptr
; ; - bc: data length
; ; output:
; ; - carry: error
; flash_program_internal:
; 	push ix
; 	pop hl
; flash_program_internal_loop:
; 	ld a, #aa  ; unlock flash
; 	ld (#8aaa), a
; 	ld a, #55
; 	ld (#8555), a
; 	ld a, #a0  ; program command
; 	ld (#8aaa), a
; 	ld a, (hl)
; 	ld (de), a
; 	push bc
; 		call check_flash_status
; 	pop bc
; 	ret c  ; carry = 1 if error (return)

; 	inc hl
; 	inc de
; 	dec bc
; 	ld a, b
; 	or c
; 	jr nz, flash_program_internal_loop
; 	ret


; ;-----------------------------------------------
; ; input:
; ; - de: address inside the sector we want to erase.
; flash_erase_internal:
; 	ld c, e
; 	ld b, d
; 	ld hl, #8aaa
; 	ld de, #8555
; 	ld (hl), l  ; #aa
; 	ld a, e  ; #55
; 	ld (de), a
; 	ld (hl), #80  ; erase prepare
; 	ld (hl), l  ; #aa
; 	ld (de), a
; 	ld a, #30  ; erase confirm
; 	ld (bc), a
; 	ld a, #ff
; 	ld d, b
; 	ld e, c
; 	; jr check_flash_status


; ;-----------------------------------------------
; ; input:
; ; - de: address where it we are expecting the value to be in
; ; - a: value we expect to be written
; check_flash_status:
; 	ld c, a

; check_flash_status_loop:
; 	ld a, (de)  ; pull byte
; 	xor c
; 	jp p, check_flash_status_exit  ; if bit7 matches,  finished
; 	xor c
; 	and #20  ; dq5 timeout?
; 	jr z, check_flash_status_loop

; 	ld a, (de)
; 	xor c
; 	jp p, check_flash_status_exit

; 	scf  ; set carry to indicate error
; 	ld a, #f0  ; if error occurs (do not leave flash rom waiting in programming mode)
; 	ld (de), a

; check_flash_status_exit:
; 	ret


;-----------------------------------------------
; This routine is adapted from: https://maxiwamoto.me/article.php?id=flash-programming
;
; FLASH DETECT (execute from RAM with DI)
;
; Probes ASCII16-X vs. ASCII16 and checks S29GL064S / M29W640GB
; Autoselect IDs in the mapped save sector at 8000h.
;
; output:
; - Z = 1 (A = #00): supported writable Flash detected
;       (flash_mode) = #01 ASCII16-X, #02 ASCII16 / MFR / C2
; - NZ = 1 (A = #01): read-only or unsupported (safe fallback)
flash_detect_internal:
    xor a
    ld (#6000), a  ; Page 1 = bank 0
    ld (#7000), a  ; Page 2 = bank 0
    call flash_compare_windows
    jr nz, flash_detect_unsupported

    ld a, #01
    ld (#7000), a  ; Page 2 = bank 1
    call flash_compare_windows
    jr z, flash_detect_unsupported  ; Mapper did not switch Page 2

    xor a
    ld (#b000), a  ; Probe ASCII16-X mirrored Page 2 register
    call flash_compare_windows
    ld a, #01  ; #01 = ASCII16-X (#b000 switched Page 2)
    jr z, flash_have_mode
    inc a  ; #02 = ASCII16 / MFR / Carnivore2

flash_have_mode:
    ld (flash_mode), a
    ld a, SAVEGAME_WRITE_PAGE  ; Map reserved #ff save bank at #8000
    ld (#7000), a

    ld a, #aa  ; Autoselect command (non-destructive)
    ld (#4aaa), a
    ld a, #55
    ld (#4555), a
    ld a, #90
    ld (#4aaa), a

    ld a, (#8000)  ; Manufacturer ID: #01 (AMD/Spansion) or #20 (ST/Micron)
    cp #01
    jr z, flash_check_dev
    cp #20
    jr nz, flash_reset_unsupported

flash_check_dev:
    ld a, (#8002)  ; Device ID byte 1: #7E (S29GL064S / M29W640GB)
    cp #7E
    jr nz, flash_reset_unsupported

    ld a, #f0  ; Return Flash to normal read-array mode
    ld (#8000), a
    xor a  ; Z = 1, A = #00 (supported)
    ret

flash_reset_unsupported:
    ld a, #f0  ; Always exit command mode just in case
    ld (#8000), a

flash_detect_unsupported:
    xor a
    ld (flash_mode), a
    inc a  ; NZ, A = #01 (read-only / unsupported)
    ret

flash_compare_windows:
    ld hl, #4000
    ld de, #8000
    ld b, #20

flash_compare_windows_loop:
    ld a, (de)
    cp (hl)
    ret nz
    inc hl
    inc de
    djnz flash_compare_windows_loop
    ret


;-----------------------------------------------
; This routine is adapted from: https://maxiwamoto.me/article.php?id=flash-programming
;
; FLASH PROGRAM (execute from RAM with DI)
;
; IX = source buffer in RAM (#c000-#ffff)
; DE = destination in mapped Flash (recommended: #8000-#9fff)
; BC = byte count (> 0)
;
; output:
; - Cy = 0: all bytes programmed and read-back verified
; - Cy = 1: timeout, DQ5 error, or read-back mismatch
flash_program_internal:
	push ix
	pop hl
flash_program_internal_loop:
    ld a, (hl)
    inc a
    jr z, flash_program_skip  ; Source byte is FFh: nothing to clear in erased slot

    ld a, #aa  ; Cycle 1: unlock 1
    ld (#4aaa), a
    ld a, #55  ; Cycle 2: unlock 2
    ld (#4555), a
    ld a, #a0  ; Cycle 3: byte-program setup
    ld (#4aaa), a

    ld a, (hl)
    ld (de), a  ; Cycle 4: program byte at target address
    call check_flash_status
    ret c  ; Timeout or DQ5 failure (already reset with #f0)

    ld a, (de)  ; Full-byte read-back in normal read-array mode
    cp (hl)  ; Catches read-only false positives on #80 - #fe!
    jr nz, flash_program_verify_fail

flash_program_skip:
    inc hl
    inc de
    dec bc
    ld a, b
    or c
    jr nz, flash_program_internal_loop
    or a  ; Cy = 0: success
    ret

flash_program_verify_fail:
    ld a, #f0
    ld (de), a
    scf
    ret


;-----------------------------------------------
; This routine is adapted from: https://maxiwamoto.me/article.php?id=flash-programming
;
; FLASH SECTOR ERASE + BLANK VERIFY (execute from RAM with DI)
;
; DE = base address inside target sector (e.g. #8000)
;
; output:
; - Cy = 0: sector erased and verified #ff across BC bytes
; - Cy = 1: erase failed or cartridge ignored command
flash_erase_internal:
    push de
	    ld hl, #4aaa
	    ld bc, #4555

	    ld (hl), l    ; #aa -> #4aaa
	    ld a, c       ; #55
	    ld (bc), a    ; #55 -> #4555
	    ld (hl), #80  ; #80 -> #4aaa (erase setup)
	    ld (hl), l    ; #aa -> #4aaa
	    ld (bc), a    ; #55 -> #4555

	    ld a, #30
	    ld (de), a  ; #30 -> target sector address (confirm erase)

	    ld a, #ff  ; Expected byte value after erase
	    call check_flash_status
    pop hl
    ret c  ; Timeout or DQ5 failure

	ld bc, 3 * SAVE_GAME_SIZE  ; number of bytes to verify that we have erased
flash_erase_is_blank:
    ld a, (hl)
    inc a  ; cp #ff
    jr nz, flash_erase_is_not_blank
    inc hl
    dec bc
    ld a, b
    or c
    jr nz, flash_erase_is_blank
    or a  ; Cy = 0: verified erased
    ret

flash_erase_is_not_blank:
    scf  ; Cy = 1: non-#ff byte remained
    ret


;-----------------------------------------------
; This routine is adapted from: https://maxiwamoto.me/article.php?id=flash-programming
;
; BOUNDED FLASH STATUS POLL (execute from RAM with DI)
;
; A  = expected final byte (or #ff for sector erase)
; DE = target Flash address being polled
;
; output:
; - Cy = 0: DQ7 matched expected value before timeout
; - Cy = 1: DQ5 error or timeout; writes F0h to reset array
check_flash_status:
    push bc
    push hl
	    ld c, a  ; C = expected byte (bit 7 = expected DQ7)
	    ld b, #20  ; Outer timeout (~2M iterations: > 2s at 3.58-7MHz)
	    ld hl, #0000  ; Inner 65536-iteration counter

check_flash_status_loop:
		    ld a, (de)  ; Read Flash status register while busy
		    xor c
		    jp p, check_flash_status_done  ; Sign bit 0 => DQ7 matches expected bit 7!

		    xor c  ; Restore raw status byte
		    and #20  ; DQ5 = 1 (exceeded internal timing limits)?
		    jr nz, check_flash_status_recheck

		    dec hl
		    ld a, h
		    or l
		    jr nz, check_flash_status_loop
	    djnz check_flash_status_loop
	    jr check_flash_status_error  ; Bounded timeout expired (command ignored / stuck)

check_flash_status_recheck:
	    ; DQ5 set: re-read once because completion can coincide with DQ5!
	    ld a, (de)
	    xor c
	    jp p, check_flash_status_done

check_flash_status_error:
	    ld a, #f0  ; Reset Flash state machine to read-array mode
	    ld (de), a
	    scf  ; Cy = 1: failure
    pop hl
    pop bc
    ret

check_flash_status_done:
    	or a  ; Ensure Cy = 0
    pop hl
    pop bc
    ret


flash_routines_RAM_end:
	org flash_routines_ROM + FLASH_ROUTINES_RAM_SIZE
flash_routines_ROM_end:

