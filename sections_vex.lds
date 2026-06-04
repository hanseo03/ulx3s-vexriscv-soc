/* sections_vex.lds
 * VexRiscv 펌웨어 링커 스크립트
 * sections_timer.lds 와 동일 — 메모리 맵 공유
 * RAM: 0x00000000, 32KB
 * VexRiscv resetVector = 0x00000000 (GenMyVexRiscv.scala 설정과 일치)
 */

MEMORY {
    RAM (xrw) : ORIGIN = 0x00000000, LENGTH = 32K
}

SECTIONS {
    /* .text.init 이 가장 먼저 — start_vex.s 의 리셋 벡터(_start) 포함 */
    .text : {
        *(.text.init)
        *(.text .text.*)
    } > RAM

    .rodata : {
        *(.rodata .rodata.*)
    } > RAM

    .data : {
        *(.data .data.*)
    } > RAM

    .bss : {
        _bss_start = .;
        *(.bss .bss.*)
        *(COMMON)
        _bss_end = .;
    } > RAM

    . = ALIGN(4);
    _end = .;
}
