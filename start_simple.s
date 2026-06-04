.section .text.init, "ax", @progbits
.global _start
_start:
    li    sp, 0x00008000   /* stack top = 32KB */
    jal   ra, main
_halt:
    j     _halt
