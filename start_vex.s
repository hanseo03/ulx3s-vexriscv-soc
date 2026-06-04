# ============================================================
# start_vex.s  --  VexRiscv 멀티태스킹 스타트업
#
# PicoRV32(start_multitask.s) 대비 핵심 차이:
#
#   PicoRV32                 │  VexRiscv (이 파일)
#  ──────────────────────────┼──────────────────────────────
#   PROGADDR_IRQ = 0x0010    │  mtvec CSR로 핸들러 주소 설정
#   getq/setq/retirq 커스텀   │  csrr/csrw/mret 표준 RISC-V
#   maskirq 커스텀 명령어     │  csrci/csrsi mstatus 표준 CSR
#   eoi 신호로 IRQ 클리어     │  타이머 비교값 쓰기로 소프트 클리어
#
# 컨텍스트 프레임 레이아웃 (132바이트 = 33 워드, 스택 위):
#   offset  0 : mepc (인터럽트 발생 시점의 PC)
#   offset  4 : x1  (ra)
#   offset  8 : x2  (sp, 인터럽트 전 원래 값)
#   offset 12 : x3  (gp)
#   offset 16 : x4  (tp)
#   offset 20 : x5  (t0)
#   ...
#   offset 124: x31 (t6)
#
# multitask_vex.c 의 task_init() 과 반드시 일치해야 함
# ============================================================

.section .text.init, "ax", @progbits
.global _start

# ----------------------------------------------------------
# 0x0000: 리셋 벡터 (VexRiscv resetVector = 0x00000000)
# ----------------------------------------------------------
_start:
    j _start_main

# ----------------------------------------------------------
# irq_handler: M-mode 타이머 인터럽트 핸들러
#   하드웨어가 자동 수행:
#     mepc    ← 인터럽트 발생 시점의 PC
#     mstatus.MPIE ← mstatus.MIE (이전 인터럽트 활성 상태 저장)
#     mstatus.MIE  ← 0 (인터럽트 중첩 방지)
#     PC ← mtvec (이 핸들러)
# ----------------------------------------------------------
.global irq_handler
irq_handler:

    # ── 1. 스택에 컨텍스트 프레임 할당 (132 = 33 × 4 바이트) ──
    addi  sp, sp, -132

    # ── 2. ra 를 먼저 저장 (이후 ra를 스크래치로 사용) ─────────
    sw    x1,   4(sp)           # frame[1] = ra

    # ── 3. mepc (인터럽트된 PC) 저장 ────────────────────────────
    csrr  x1, mepc
    sw    x1,   0(sp)           # frame[0] = mepc

    # ── 4. 원래 sp 저장 (= 현재 sp + 132) ──────────────────────
    addi  x1, sp, 132
    sw    x1,   8(sp)           # frame[2] = 원래 sp

    # ── 5. ra 복원 후 x3~x31 저장 ────────────────────────────────
    lw    x1,   4(sp)           # ra 복원
    sw    x1,   4(sp)           # (이미 저장됨, no-op이지만 명시)

    sw    x3,  12(sp)
    sw    x4,  16(sp)
    sw    x5,  20(sp)
    sw    x6,  24(sp)
    sw    x7,  28(sp)
    sw    x8,  32(sp)
    sw    x9,  36(sp)
    sw    x10, 40(sp)
    sw    x11, 44(sp)
    sw    x12, 48(sp)
    sw    x13, 52(sp)
    sw    x14, 56(sp)
    sw    x15, 60(sp)
    sw    x16, 64(sp)
    sw    x17, 68(sp)
    sw    x18, 72(sp)
    sw    x19, 76(sp)
    sw    x20, 80(sp)
    sw    x21, 84(sp)
    sw    x22, 88(sp)
    sw    x23, 92(sp)
    sw    x24, 96(sp)
    sw    x25,100(sp)
    sw    x26,104(sp)
    sw    x27,108(sp)
    sw    x28,112(sp)
    sw    x29,116(sp)
    sw    x30,120(sp)
    sw    x31,124(sp)

    # ── 6. schedule(current_sp) 호출 → 다음 태스크 sp 반환 ──────
    #    schedule() 내부에서 REG_TIMER_CMP 에 쓰기 → timer_irq 클리어
    #    → mret 시점에 MTIP=0 이므로 즉시 재인터럽트 없음
    mv    a0, sp
    jal   ra, schedule
    mv    sp, a0                # sp = 다음 태스크의 컨텍스트 프레임

    # ── 7. 다음 태스크 PC → mepc 에 설정 ────────────────────────
    lw    a0, 0(sp)
    csrw  mepc, a0

    # ── 8. 컨텍스트 복원 (x3~x31 먼저, sp는 마지막) ─────────────
    lw    x1,   4(sp)
    lw    x3,  12(sp)
    lw    x4,  16(sp)
    lw    x5,  20(sp)
    lw    x6,  24(sp)
    lw    x7,  28(sp)
    lw    x8,  32(sp)
    lw    x9,  36(sp)
    lw    x10, 40(sp)
    lw    x11, 44(sp)
    lw    x12, 48(sp)
    lw    x13, 52(sp)
    lw    x14, 56(sp)
    lw    x15, 60(sp)
    lw    x16, 64(sp)
    lw    x17, 68(sp)
    lw    x18, 72(sp)
    lw    x19, 76(sp)
    lw    x20, 80(sp)
    lw    x21, 84(sp)
    lw    x22, 88(sp)
    lw    x23, 92(sp)
    lw    x24, 96(sp)
    lw    x25,100(sp)
    lw    x26,104(sp)
    lw    x27,108(sp)
    lw    x28,112(sp)
    lw    x29,116(sp)
    lw    x30,120(sp)
    lw    x31,124(sp)
    lw    x2,   8(sp)           # sp 마지막 복원

    # ── 9. mret: mepc로 점프 + MIE ← MPIE (인터럽트 재활성화) ───
    mret

# ----------------------------------------------------------
# start_first_task()
#   첫 번째 태스크 시작 (main → 이 함수 → 절대 반환 안 함)
#   mret 를 이용해 일반 함수처럼 태스크로 진입
# ----------------------------------------------------------
.global start_first_task
start_first_task:
    # tasks[0].sp 로드
    la    a1, tasks
    lw    sp, 0(a1)             # sp = tasks[0].sp (컨텍스트 프레임)

    # mepc = tasks[0] PC
    lw    a0, 0(sp)
    csrw  mepc, a0

    # mstatus.MPIE = 1  →  mret 후 MIE=1 (인터럽트 활성화)
    li    a0, 0x80
    csrs  mstatus, a0

    # 레지스터 복원
    lw    x1,   4(sp)
    lw    x3,  12(sp)
    lw    x4,  16(sp)
    lw    x5,  20(sp)
    lw    x6,  24(sp)
    lw    x7,  28(sp)
    lw    x8,  32(sp)
    lw    x9,  36(sp)
    lw    x10, 40(sp)
    lw    x11, 44(sp)
    lw    x12, 48(sp)
    lw    x13, 52(sp)
    lw    x14, 56(sp)
    lw    x15, 60(sp)
    lw    x16, 64(sp)
    lw    x17, 68(sp)
    lw    x18, 72(sp)
    lw    x19, 76(sp)
    lw    x20, 80(sp)
    lw    x21, 84(sp)
    lw    x22, 88(sp)
    lw    x23, 92(sp)
    lw    x24, 96(sp)
    lw    x25,100(sp)
    lw    x26,104(sp)
    lw    x27,108(sp)
    lw    x28,112(sp)
    lw    x29,116(sp)
    lw    x30,120(sp)
    lw    x31,124(sp)
    lw    x2,   8(sp)           # sp 마지막

    mret                        # 태스크 A의 PC로 점프, 인터럽트 활성화

# ----------------------------------------------------------
# _start_main: 펌웨어 진입점
# ----------------------------------------------------------
_start_main:
    # 스택 포인터 초기화 (RAM 끝 = 0x8000 = 32KB)
    li    sp, 0x00008000

    # mtvec 설정 (Direct mode: bit[1:0]=00, 모든 인터럽트 → irq_handler)
    la    t0, irq_handler
    csrw  mtvec, t0

    # BSS 영역 클리어
    la    t0, _bss_start
    la    t1, _bss_end
_bss_loop:
    bge   t0, t1, _bss_done
    sw    x0, 0(t0)
    addi  t0, t0, 4
    j     _bss_loop
_bss_done:
    jal   ra, main

_halt:
    j     _halt
