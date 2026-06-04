.section .text.init, "ax", @progbits
.global _start
_start:
    /* No branch - just write LED = 0xAA directly */
    lui  x15, 0x2000          /* x15 = 0x02000000 */
    li   x14, 0xAA            /* x14 = 0xAA */
    sw   x14, 0(x15)          /* REG_LED = 0xAA  --> dBus store! */
_halt:
    j    _halt
