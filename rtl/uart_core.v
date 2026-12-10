`timescale 1ns/1ps
// uart_core.v -- 8N1 UART transmitter + receiver, runtime-programmable baud divider
//
//   bit period = baud_div + 1 clk cycles
//   baud_div   >= 3 recommended (RX samples mid-bit at (baud_div>>1)+1 cycles after the start edge)
//
// TX: pulse tx_valid for one cycle while tx_ready=1; the byte is latched and sent LSB first.
// RX: rx_valid pulses for one cycle when a frame completes; rx_data / rx_frame_err are held
//     until the next frame. rx_frame_err=1 means the stop bit was sampled low.
//
// Reset is asynchronous, active low. The RX input passes through a 2-flop synchroniser.
`default_nettype none

module uart_core #(
    parameter DIV_W = 16
) (
    input  wire             clk,
    input  wire             rst_n,
    input  wire [DIV_W-1:0] baud_div,

    // transmit
    input  wire [7:0]       tx_data,
    input  wire             tx_valid,
    output wire             tx_ready,
    output wire             txd,

    // receive
    input  wire             rxd,
    output reg  [7:0]       rx_data,
    output reg              rx_valid,
    output reg              rx_frame_err
);

    // ------------------------------------------------------------------ TX
    reg [9:0]       tx_shift;   // {stop, data[7:0], start}; LSB leaves first
    reg [3:0]       tx_cnt;     // bit index 0..9
    reg [DIV_W-1:0] tx_baud;    // cycles left in current bit
    reg             tx_busy;

    assign txd      = tx_shift[0];
    assign tx_ready = ~tx_busy;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_shift <= 10'h3FF;
            tx_cnt   <= 4'd0;
            tx_baud  <= {DIV_W{1'b0}};
            tx_busy  <= 1'b0;
        end else if (!tx_busy) begin
            if (tx_valid) begin
                tx_shift <= {1'b1, tx_data, 1'b0};
                tx_cnt   <= 4'd0;
                tx_baud  <= baud_div;
                tx_busy  <= 1'b1;
            end
        end else if (tx_baud == {DIV_W{1'b0}}) begin
            tx_baud  <= baud_div;
            tx_shift <= {1'b1, tx_shift[9:1]};   // shift in idle-high
            tx_cnt   <= tx_cnt + 4'd1;
            if (tx_cnt == 4'd9)
                tx_busy <= 1'b0;                 // stop bit complete
        end else begin
            tx_baud <= tx_baud - {{(DIV_W-1){1'b0}}, 1'b1};
        end
    end

    // ------------------------------------------------------------------ RX
    reg [1:0]       rxd_sync;
    reg             rx_prev;
    reg             rx_busy;
    reg [3:0]       rx_cnt;     // 0: start-bit check, 1..8: data, 9: stop
    reg [DIV_W-1:0] rx_baud;
    reg [7:0]       rx_shift;

    wire rx_in = rxd_sync[1];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rxd_sync     <= 2'b11;
            rx_prev      <= 1'b1;
            rx_busy      <= 1'b0;
            rx_cnt       <= 4'd0;
            rx_baud      <= {DIV_W{1'b0}};
            rx_shift     <= 8'd0;
            rx_data      <= 8'd0;
            rx_valid     <= 1'b0;
            rx_frame_err <= 1'b0;
        end else begin
            rxd_sync <= {rxd_sync[0], rxd};
            rx_prev  <= rx_in;
            rx_valid <= 1'b0;

            if (!rx_busy) begin
                // falling edge starts a frame (edge, not level: a held-low break does not retrigger)
                if (rx_prev && !rx_in) begin
                    rx_busy <= 1'b1;
                    rx_cnt  <= 4'd0;
                    rx_baud <= {1'b0, baud_div[DIV_W-1:1]};   // half a bit
                end
            end else if (rx_baud == {DIV_W{1'b0}}) begin
                rx_baud <= baud_div;
                if (rx_cnt == 4'd0) begin
                    if (rx_in) rx_busy <= 1'b0;               // glitch, not a start bit
                    rx_cnt <= 4'd1;
                end else if (rx_cnt <= 4'd8) begin
                    rx_shift <= {rx_in, rx_shift[7:1]};
                    rx_cnt   <= rx_cnt + 4'd1;
                end else begin
                    rx_data      <= rx_shift;
                    rx_frame_err <= ~rx_in;
                    rx_valid     <= 1'b1;
                    rx_busy      <= 1'b0;
                end
            end else begin
                rx_baud <= rx_baud - {{(DIV_W-1){1'b0}}, 1'b1};
            end
        end
    end

endmodule

`default_nettype wire
