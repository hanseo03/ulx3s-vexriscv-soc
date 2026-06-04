// top_vex.v -- VexRiscv SoC 탑레벨
// top.v (PicoRV32) 와 동일한 포트 구성

module top_vex (
    input  clk_25mhz,
    input  [6:0] btn,
    output [7:0] led,
    output ftdi_rxd,
    input  ftdi_txd,
    output wifi_gpio0
);

assign wifi_gpio0 = btn[0];  // btn[0] 누르면 ESP32/OLED 모드

attosoc_vex soc (
    .clk     (clk_25mhz),
    .reset_n (btn[0]   ),    // btn[0] = 리셋 (active-LOW, PicoRV32와 동일)
    .led     (led      ),
    .btn     (btn      ),
    .uart_tx (ftdi_rxd ),
    .uart_rx (ftdi_txd )
);

endmodule
