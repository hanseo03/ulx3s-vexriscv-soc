/* Hardware-only blink test — no CPU, no SoC.
 * If LED[7] blinks ~0.75Hz, FPGA programming is working.
 * If nothing happens, there is a programming issue. */
module top_vex (
    input  clk_25mhz,
    input  [6:0] btn,
    output [7:0] led,
    output ftdi_rxd,
    input  ftdi_txd,
    output wifi_gpio0
);

assign wifi_gpio0 = btn[0];
assign ftdi_rxd = 1'b1;

reg [24:0] cnt = 0;
always @(posedge clk_25mhz)
    cnt <= cnt + 1;

assign led = cnt[24:17];   /* all 8 LEDs count up, LED[7] blinks ~0.75Hz */

endmodule
