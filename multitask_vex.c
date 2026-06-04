/*
 * multitask_vex.c -- VexRiscv 선제적 멀티태스킹 데모
 *
 * multitask.c (PicoRV32) 와 동일한 동작:
 *   Task A: LED 바이너리 카운터 (0x00 → 0xFF)
 *   Task B: F1 버튼 누를 때 "taskB!\n" UART 출력
 *
 * PicoRV32 대비 변경점:
 *  ┌─────────────────────────────────────────────────────────┐
 *  │  PicoRV32                │  VexRiscv (이 파일)          │
 *  ├─────────────────────────────────────────────────────────┤
 *  │  maskirq(커스텀 명령어)  │  irq_disable/enable (CSR)    │
 *  │  maskirq(0xFFFFFFFE)     │  irq_enable() → mie.MTIE +  │
 *  │                          │              mstatus.MIE    │
 *  │  extern maskirq(u32)     │  인라인 어셈 함수            │
 *  │  PROGADDR_IRQ 하드코딩   │  mtvec CSR (start_vex.s)    │
 *  └─────────────────────────────────────────────────────────┘
 *
 * 컨텍스트 프레임 레이아웃 (start_vex.s 와 반드시 일치):
 *   word  0 (offset  0): mepc (인터럽트 PC)
 *   word  1 (offset  4): x1  ra
 *   word  2 (offset  8): x2  sp (원래 값)
 *   word  3 (offset 12): x3  gp
 *   ...
 *   word 31 (offset 124): x31 t6
 */

#include <stdint.h>

extern void start_first_task(void);

/* ── 레지스터 맵 (attosoc_vex.v 와 동일) ─────────────── */
#define REG_LED       (*(volatile uint32_t *)0x02000000)
#define REG_UART_DIV  (*(volatile uint32_t *)0x02000004)
#define REG_UART_DATA (*(volatile uint32_t *)0x02000008)
#define REG_BTN       (*(volatile uint32_t *)0x02000010)
#define REG_TIMER_CMP (*(volatile uint32_t *)0x02000018)

#define UART_BAUD_DIV  217
#define CLOCK_HZ       25000000UL
#define TIMER_PERIOD   (CLOCK_HZ / 50)  /* 20ms */

/* ── 인터럽트 제어 (표준 RISC-V CSR) ──────────────────
 *
 *  PicoRV32:   maskirq(0)           → 모든 IRQ 비활성화
 *              maskirq(0xFFFFFFFE)  → irq[0] 활성화
 *
 *  VexRiscv:   mstatus.MIE 비트로 전역 활성/비활성
 *              mie.MTIE(bit 7) 로 타이머 인터럽트 활성화
 */
static inline void irq_disable(void) {
    /* mstatus.MIE(bit 3) = 0 → 모든 인터럽트 비활성화 */
    asm volatile("csrci mstatus, 0x8");
}

static inline void irq_enable(void) {
    /* mstatus.MIE(bit 3) = 1 → 인터럽트 활성화 */
    asm volatile("csrsi mstatus, 0x8");
}

static inline void timer_irq_enable(void) {
    /* mie.MTIE(bit 7) = 1 → 머신 타이머 인터럽트 활성화 */
    asm volatile("li t0, 0x80; csrs mie, t0" ::: "t0");
}

/* ── UART ─────────────────────────────────────────────── */
static void uart_putchar(char c)
{
    if (c == '\n') uart_putchar('\r');
    while (REG_UART_DATA & 0x100);
    REG_UART_DATA = (uint8_t)c;
}
static void uart_puts(const char *s) { while (*s) uart_putchar(*s++); }
static void uart_putuint(uint32_t v)
{
    if (v == 0) { uart_putchar('0'); return; }
    char buf[10]; int i = 0;
    while (v) { buf[i++] = '0' + (v % 10); v /= 10; }
    while (i--) uart_putchar(buf[i]);
}

/* ── TCB & 스택 ───────────────────────────────────────── */
#define STACK_WORDS  256    /* 1KB per task */

typedef struct { uint32_t sp; } TCB;

TCB      tasks[2];          /* start_vex.s 에서 참조 */
volatile int current_task = 0;

static uint32_t task0_stack[STACK_WORDS];
static uint32_t task1_stack[STACK_WORDS];

/* ── task_init ────────────────────────────────────────────
 * 태스크 초기 컨텍스트 프레임 구성
 * start_vex.s 의 프레임 레이아웃과 반드시 일치
 */
static void task_init(int id, void (*func)(void),
                      uint32_t *stack_top)
{
    uint32_t *frame = stack_top - 33;  /* 33 words × 4 = 132 bytes */
    for (int i = 0; i < 33; i++) frame[i] = 0;
    frame[0] = (uint32_t)func;         /* offset  0: mepc (진입 PC) */
    frame[2] = (uint32_t)stack_top;    /* offset  8: 원래 sp */
    tasks[id].sp = (uint32_t)frame;
}

/* ── schedule ─────────────────────────────────────────────
 * IRQ 핸들러(start_vex.s irq_handler)에서 호출
 * current_sp: 인터럽트된 태스크의 프레임 포인터
 * 반환값:     다음 태스크의 프레임 포인터
 *
 * REG_TIMER_CMP 쓰기 → attosoc_vex.v 에서 timer_irq 클리어
 * → mret 시점에 MTIP=0 → 즉시 재인터럽트 없음
 */
uint32_t schedule(uint32_t current_sp)
{
    tasks[current_task].sp = current_sp;
    current_task ^= 1;                  /* % 2 금지: libgcc 호출 → 스택 손상 */
    REG_TIMER_CMP = TIMER_PERIOD;       /* 타이머 리셋 + IRQ 클리어 */
    return tasks[current_task].sp;
}

/* ── Task A: LED 바이너리 카운터 ─────────────────────── */
static void task_a(void)
{
    uint8_t led = 0;
    while (1) {
        REG_LED = led++;
        for (volatile uint32_t i = 0; i < 80000; i++);
    }
}

/* ── Task B: F1 버튼 → UART 출력 (falling edge 감지) ── */
static void task_b(void)
{
    uint32_t btn_prev = 1;   /* 1 = 안눌림 (active LOW) */
    while (1) {
        uint32_t btn_now = (REG_BTN >> 2) & 1;  /* btn[2] = F1 */
        if (btn_prev == 1 && btn_now == 0) {     /* falling edge */
            /*
             * 인터럽트 비활성화: UART 출력 중 컨텍스트 스위치 방지
             * PicoRV32: maskirq(0)
             * VexRiscv: csrci mstatus, 0x8 (mstatus.MIE = 0)
             */
            irq_disable();
            uart_puts("taskB!\n");
            irq_enable();
            for (volatile uint32_t i = 0; i < 50000; i++);  /* debounce 2ms */
        }
        btn_prev = btn_now;
    }
}

/* ── main ─────────────────────────────────────────────── */
int main(void)
{
    REG_UART_DIV = UART_BAUD_DIV;
    uart_puts("=== VexRiscv multitask start ===\n");
    uart_puts("Task A: LED counter\n");
    uart_puts("Task B: UART output on F1\n\n");

    task_init(0, task_a, task0_stack + STACK_WORDS);
    task_init(1, task_b, task1_stack + STACK_WORDS);

    /*
     * 타이머 설정:
     *   PicoRV32: REG_TIMER_CMP = ... + maskirq(0xFFFFFFFE)
     *   VexRiscv: REG_TIMER_CMP = ... + mie.MTIE + mstatus는 start_first_task에서 설정
     */
    REG_TIMER_CMP = TIMER_PERIOD;

    /*
     * mie.MTIE = 1: 타이머 인터럽트 활성화
     * (mstatus.MIE는 start_first_task → mret 에서 MPIE=1 → MIE=1 로 설정됨)
     */
    timer_irq_enable();

    uart_puts("Starting...\n");
    start_first_task();  /* 절대 반환 안 함 */

    return 0;
}

