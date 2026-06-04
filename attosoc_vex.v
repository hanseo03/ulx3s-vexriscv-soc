/*
 *  attosoc_vex.v  --  VexRiscv 기반 ECP5 SoC
 *
 *  attosoc.v (PicoRV32) 와 동일한 메모리 맵:
 *    0x00000000  RAM  32KB  (firmware.hex 초기화)
 *    0x02000000  LED  출력 레지스터 (8비트)
 *    0x02000004  UART clock divisor
 *    0x02000008  UART data TX/RX
 *    0x02000010  버튼 입력 (btn[6:0], 액티브 LOW)
 *    0x02000014  타이머 카운터 (읽기 전용)
 *    0x02000018  타이머 비교값 (쓰기 시 카운터·IRQ 리셋)
 *
 *  IRQ:
 *    타이머 IRQ → VexRiscv timerInterrupt 핀 → M-mode MTIP
 *    (표준 RISC-V CSR: mtvec/mepc/mstatus/mie)
 *
 *  PicoRV32 대비 주요 차이:
 *    - 커스텀 명령어(getq/setq/retirq/maskirq) 없음
 *    - eoi 신호 없음 (타이머 IRQ 클리어는 소프트웨어 write)
 *    - 버스: iBus + dBus 두 포트 → 내부 아비터로 단일 native bus 변환
 *    - 리셋: active-HIGH (PicoRV32는 active-LOW)
 */

module attosoc_vex (
    input  clk,
    input  reset_n,          // 보드 버튼 (active-LOW)
    output [7:0] led,
    input  [6:0] btn,
    output uart_tx,
    input  uart_rx
);

    // ================================================================
    //  리셋 생성
    // ================================================================
    reg [5:0] reset_cnt = 0;
    wire      resetn    = &reset_cnt;   // 64클럭 후 해제

    always @(posedge clk) begin
        if (!reset_n)
            reset_cnt <= 0;
        else
            reset_cnt <= reset_cnt + !resetn;
    end

    wire vex_reset = !resetn;           // VexRiscv active-HIGH reset

    // ================================================================
    //  내부 메모리 (32KB, firmware.hex 초기화)
    // ================================================================
    parameter integer MEM_WORDS = 8192;

    reg [31:0] ram [0:MEM_WORDS-1];
    initial $readmemh("firmware.hex", ram);

    reg [31:0] ram_rdata;
    reg        ram_ready;

    // ================================================================
    //  Native 메모리 버스 신호
    //  (PicoRV32 스타일과 동일 → 페리페럴 코드 재사용)
    // ================================================================
    wire        mem_valid;
    wire        mem_ready;
    wire [31:0] mem_addr;
    wire [31:0] mem_wdata;
    wire [3:0]  mem_wstrb;
    wire [31:0] mem_rdata;

    // ================================================================
    //  VexRiscv iBus/dBus → Native 버스 브릿지
    //
    //  동작 원리:
    //    ① cmd 수신 (take_d 또는 take_i) → 요청 레지스터에 저장
    //    ② 다음 클럭: mem_valid=1 → 메모리/페리페럴 처리
    //    ③ mem_ready=1 → rsp_valid 발생, VexRiscv 파이프라인 재개
    //
    //  타이밍:
    //    - RAM 읽기/쓰기: cmd 수신 후 2클럭에 rsp_valid
    //    - IO 읽기(버튼/타이머): cmd 수신 후 1클럭에 rsp_valid
    //    - IO 쓰기(LED): cmd 수신 후 2클럭에 rsp_valid
    // ================================================================

    // VexRiscv 버스 포트
    wire        iBus_cmd_valid;
    wire        iBus_cmd_ready;
    wire [31:0] iBus_cmd_payload_pc;
    wire        iBus_rsp_valid;
    wire        iBus_rsp_payload_error;
    wire [31:0] iBus_rsp_payload_inst;

    wire        dBus_cmd_valid;
    wire        dBus_cmd_ready;
    wire        dBus_cmd_payload_wr;
    wire [3:0]  dBus_cmd_payload_mask;
    wire [31:0] dBus_cmd_payload_address;
    wire [31:0] dBus_cmd_payload_data;
    wire [1:0]  dBus_cmd_payload_size;
    wire        dBus_rsp_ready;
    wire        dBus_rsp_error;
    wire [31:0] dBus_rsp_data;

    // 아비터 상태 레지스터
    reg        ibus_pend = 0, dbus_pend = 0;
    reg [31:0] bus_addr_r;
    reg [31:0] bus_wdata_r;
    reg [3:0]  bus_wstrb_r;

    wire can_take = !ibus_pend && !dbus_pend;
    wire take_d   = dBus_cmd_valid && can_take;              // dBus 우선
    wire take_i   = iBus_cmd_valid && can_take && !dBus_cmd_valid;

    assign dBus_cmd_ready = take_d;
    assign iBus_cmd_ready = take_i;

    always @(posedge clk) begin
        if (take_d) begin
            dbus_pend   <= 1;
            bus_addr_r  <= dBus_cmd_payload_address;
            bus_wdata_r <= dBus_cmd_payload_data;
            bus_wstrb_r <= dBus_cmd_payload_wr ? dBus_cmd_payload_mask : 4'b0000;
        end else if (take_i) begin
            ibus_pend   <= 1;
            bus_addr_r  <= iBus_cmd_payload_pc;
            bus_wdata_r <= 32'b0;
            bus_wstrb_r <= 4'b0000;
        end
        if (mem_ready) begin
            dbus_pend <= 0;
            ibus_pend <= 0;
        end
    end

    assign mem_valid = ibus_pend || dbus_pend;
    assign mem_addr  = bus_addr_r;
    assign mem_wdata = bus_wdata_r;
    assign mem_wstrb = bus_wstrb_r;

    // VexRiscv 응답
    assign dBus_rsp_ready        = dbus_pend && mem_ready;
    assign dBus_rsp_error        = 1'b0;
    assign dBus_rsp_data         = mem_rdata;
    assign iBus_rsp_valid        = ibus_pend && mem_ready;
    assign iBus_rsp_payload_inst = mem_rdata;
    assign iBus_rsp_payload_error = 1'b0;

    // ================================================================
    //  RAM 접근 (주소 [31:24] == 0x00)
    // ================================================================
    always @(posedge clk) begin
        ram_ready <= 1'b0;
        if (mem_addr[31:24] == 8'h00 && mem_valid && !ram_ready) begin
            if (mem_wstrb[0]) ram[mem_addr[23:2]][7:0]   <= mem_wdata[7:0];
            if (mem_wstrb[1]) ram[mem_addr[23:2]][15:8]  <= mem_wdata[15:8];
            if (mem_wstrb[2]) ram[mem_addr[23:2]][23:16] <= mem_wdata[23:16];
            if (mem_wstrb[3]) ram[mem_addr[23:2]][31:24] <= mem_wdata[31:24];
            ram_rdata <= ram[mem_addr[23:2]];
            ram_ready <= 1'b1;
        end
    end

    // ================================================================
    //  IO 메모리 (주소 [31:24] > 0x01)
    // ================================================================
    wire        iomem_valid;
    reg         iomem_ready;
    wire [31:0] iomem_addr;
    wire [31:0] iomem_wdata;
    wire [3:0]  iomem_wstrb;
    wire [31:0] iomem_rdata;

    assign iomem_valid = mem_valid && (mem_addr[31:24] > 8'h01);
    assign iomem_wstrb = mem_wstrb;
    assign iomem_addr  = mem_addr;
    assign iomem_wdata = mem_wdata;

    // UART 레지스터 (simpleuart)
    wire        simpleuart_reg_div_sel = mem_valid && (mem_addr == 32'h0200_0004);
    wire [31:0] simpleuart_reg_div_do;

    wire        simpleuart_reg_dat_sel = mem_valid && (mem_addr == 32'h0200_0008);
    wire [31:0] simpleuart_reg_dat_do;
    wire        simpleuart_reg_dat_wait;

    // 버튼 레지스터 (0x02000010, 읽기 전용)
    wire        btn_reg_sel = mem_valid && (mem_addr == 32'h0200_0010);
    wire [31:0] btn_reg_do  = {25'b0, btn};

    // ================================================================
    //  타이머 페리페럴
    //  0x02000014: 카운터 (읽기 전용)
    //  0x02000018: 비교값 (쓰기 시 카운터·IRQ 클리어)
    // ================================================================
    reg [7:0]  led_reg   = 0;
    reg [31:0] timer_cnt = 0;
    reg [31:0] timer_cmp = 0;
    reg        timer_irq = 0;

    wire timer_cnt_sel = mem_valid && (mem_addr == 32'h0200_0014);
    wire timer_cmp_sel = mem_valid && (mem_addr == 32'h0200_0018);

    // VexRiscv timerInterrupt → Machine Timer Interrupt (MTIP in mip)
    // level-triggered: IRQ 클리어는 소프트웨어가 timer_cmp에 써서 수행
    wire timerInterrupt = timer_irq;

    // IO 처리
    always @(posedge clk) begin
        iomem_ready <= 1'b0;

        // 타이머 카운터 증가
        timer_cnt <= timer_cnt + 1;

        // 카운터 == 비교값 → IRQ 발생 + 카운터 리셋
        if (timer_cmp != 0 && timer_cnt == timer_cmp) begin
            timer_irq <= 1'b1;
            timer_cnt <= 32'b0;
        end

        // LED 쓰기 (0x02000000)
        if (iomem_valid && iomem_wstrb[0] && mem_addr == 32'h0200_0000) begin
            led_reg     <= iomem_wdata[7:0];
            iomem_ready <= 1'b1;
        end

        // 타이머 비교값 쓰기 (0x02000018) — 쓰면 카운터·IRQ도 리셋
        if (iomem_valid && iomem_wstrb[0] && mem_addr == 32'h0200_0018) begin
            timer_cmp   <= iomem_wdata;
            timer_cnt   <= 32'b0;
            timer_irq   <= 1'b0;    // IRQ 클리어 (PicoRV32의 eoi 역할)
            iomem_ready <= 1'b1;
        end
    end

    // mem_ready 합성
    assign mem_ready = (iomem_valid && iomem_ready) ||
                       simpleuart_reg_div_sel ||
                       (simpleuart_reg_dat_sel && !simpleuart_reg_dat_wait) ||
                       btn_reg_sel    ||
                       timer_cnt_sel  ||
                       timer_cmp_sel  ||
                       ram_ready;

    // mem_rdata 멀티플렉서
    assign mem_rdata = simpleuart_reg_div_sel ? simpleuart_reg_div_do  :
                       simpleuart_reg_dat_sel ? simpleuart_reg_dat_do  :
                       btn_reg_sel            ? btn_reg_do              :
                       timer_cnt_sel          ? timer_cnt               :
                       timer_cmp_sel          ? timer_cmp               :
                       ram_rdata;

    // ================================================================
    //  VexRiscv CPU 인스턴스
    // ================================================================
    VexRiscv cpu (
        .clk                     (clk          ),
        .reset                   (vex_reset    ),   // active-HIGH

        .iBus_cmd_valid          (iBus_cmd_valid          ),
        .iBus_cmd_ready          (iBus_cmd_ready          ),
        .iBus_cmd_payload_pc     (iBus_cmd_payload_pc     ),
        .iBus_rsp_valid          (iBus_rsp_valid          ),
        .iBus_rsp_payload_error  (iBus_rsp_payload_error  ),
        .iBus_rsp_payload_inst   (iBus_rsp_payload_inst   ),

        .dBus_cmd_valid          (dBus_cmd_valid          ),
        .dBus_cmd_ready          (dBus_cmd_ready          ),
        .dBus_cmd_payload_wr     (dBus_cmd_payload_wr     ),
        .dBus_cmd_payload_mask   (dBus_cmd_payload_mask   ),
        .dBus_cmd_payload_address(dBus_cmd_payload_address),
        .dBus_cmd_payload_data   (dBus_cmd_payload_data   ),
        .dBus_cmd_payload_size   (dBus_cmd_payload_size   ),
        .dBus_rsp_ready          (dBus_rsp_ready          ),
        .dBus_rsp_error          (dBus_rsp_error          ),
        .dBus_rsp_data           (dBus_rsp_data           ),

        .timerInterrupt          (timerInterrupt  ),  // ← 타이머 IRQ
        .externalInterrupt       (1'b0            ),
        .softwareInterrupt       (1'b0            )
    );

    // ================================================================
    //  DEBUG: LED shows bus activity (sticky bits, cleared on reset)
    //  led[0] = iBus_cmd_valid ever fired
    //  led[1] = iBus_cmd_ready ever fired
    //  led[2] = iBus_rsp_valid ever fired
    //  led[3] = dBus_cmd_valid ever fired
    //  led[4] = dBus_cmd_ready ever fired
    //  led[5] = dBus_rsp_ready ever fired
    //  led[6] = ibus_pend ever 1
    //  led[7] = dbus_pend ever 1
    // ================================================================
    // ── 디버그 LED ────────────────────────────────────────────────────
    //  LED[3:0] = iBus_rsp_valid 발생 횟수 (fetch 횟수, 최대 15)
    //             0x0 → fetch 한 번도 없음 (RAM 초기화 실패)
    //             0x1 → 1번째 명령어만 fetch (lui, PC=0)
    //             0x2 → 2번째 명령어까지 fetch (addi, PC=4)
    //             0x3 → 3번째 명령어까지 fetch (sw, PC=8)
    //             0x4+ → j_halt 도달 (PC=12 반복 fetch)
    //  LED[4]   = dBus_cmd_valid 발생 sticky (sw 명령어 실행 여부)
    //  LED[5]   = dBus_rsp_ready 발생 sticky (sw 응답 완료 여부)
    //  LED[6]   = iBus_rsp_valid 발생 sticky (= LED[3:0] != 0 이면 동일)
    //  LED[7]   = vex_reset sticky (리셋 신호 정상 동작 확인)
    // LED[3:0] = iBus cmd 전송 횟수 (take_i 발생 횟수, 최대 15)
    //            1 → 명령어 1개만 전송 (두 번째 fetch 명령 자체가 안 됨 = 파이프라인 stall)
    //            2+→ 명령어 여러 개 전송됨
    // LED[7:4] = iBus 응답 횟수 (iBus_rsp_valid 발생 횟수, 최대 15)
    //            cmd 횟수 > rsp 횟수 → 응답이 안 옴 (RAM or 타이밍 문제)
    //            cmd 횟수 == rsp 횟수 → 정상 (파이프라인 downstream 문제)
    // 두 번째 take_i 발생 시 bus_addr_r 상위 바이트를 LED에 표시
    // 정상: 0x00 (RAM 영역, ram_ready가 와야 함)
    // 비정상: 0x02 (IO 영역, 절대 iBus fetch 주소가 오면 안 됨)
    assign led = led_reg;

    // ================================================================
    //  UART (simpleuart — PicoRV32 버전과 동일)
    // ================================================================
    wire uart_break;  // simpleuart break signal (미사용 — CPU reset 없음)

    simpleuart simpleuart (
        .clk         (clk          ),
        .resetn      (resetn       ),
        .ser_tx      (uart_tx      ),
        .ser_rx      (uart_rx      ),
        .break       (uart_break   ),
        .reg_div_we  (simpleuart_reg_div_sel ? mem_wstrb : 4'b0000),
        .reg_div_di  (mem_wdata),
        .reg_div_do  (simpleuart_reg_div_do),
        .reg_dat_we  (simpleuart_reg_dat_sel ? mem_wstrb[0] : 1'b0),
        .reg_dat_re  (simpleuart_reg_dat_sel && !mem_wstrb),
        .reg_dat_di  (mem_wdata),
        .reg_dat_do  (simpleuart_reg_dat_do),
        .reg_dat_wait(simpleuart_reg_dat_wait)
    );

endmodule
