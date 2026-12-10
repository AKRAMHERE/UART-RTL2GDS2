// Self-checking testbench for uart_core. Run: make sim
`timescale 1ns/1ps
module tb_uart_core;
    localparam DIV_W = 16;
    localparam TCLK  = 20;                 // 50 MHz

    reg              clk = 0, rst_n = 0;
    reg  [DIV_W-1:0] baud_div = 16'd7;
    reg  [7:0]       tx_data = 0;
    reg              tx_valid = 0;
    wire             tx_ready, txd;
    reg              loopback = 1;
    reg              rxd_tb = 1;
    wire             rxd = loopback ? txd : rxd_tb;
    wire [7:0]       rx_data;
    wire             rx_valid, rx_frame_err;

    uart_core #(.DIV_W(DIV_W)) dut (
        .clk(clk), .rst_n(rst_n), .baud_div(baud_div),
        .tx_data(tx_data), .tx_valid(tx_valid), .tx_ready(tx_ready), .txd(txd),
        .rxd(rxd), .rx_data(rx_data), .rx_valid(rx_valid), .rx_frame_err(rx_frame_err)
    );

    always #(TCLK/2) clk = ~clk;

    integer errors = 0;
    integer checks = 0;
    task check(input cond, input [8*48-1:0] msg);
        begin
            checks = checks + 1;
            if (!cond) begin
                errors = errors + 1;
                $display("FAIL @%0t: %0s", $time, msg);
            end
        end
    endtask

    // ---- RX monitor: captures rx_valid pulses
    integer rx_count = 0;
    reg [7:0] rx_last;
    reg       rx_last_err;
    always @(posedge clk) if (rx_valid) begin
        rx_count    <= rx_count + 1;
        rx_last     <= rx_data;
        rx_last_err <= rx_frame_err;
    end

    // ---- send one byte through TX, wait for completion
    task send(input [7:0] b);
        begin
            while (!tx_ready) @(posedge clk);
            @(negedge clk); tx_data = b; tx_valid = 1;
            @(negedge clk); tx_valid = 0;
        end
    endtask

    task loop_byte(input [7:0] b);
        integer n0;
        begin
            n0 = rx_count;
            send(b);
            // wait up to 12 bit periods for the frame to arrive
            repeat (12 * (baud_div + 1) + 8) @(posedge clk);
            check(rx_count == n0 + 1, "loopback: exactly one rx_valid");
            check(rx_last == b,       "loopback: data matches");
            check(rx_last_err == 0,   "loopback: no frame error");
        end
    endtask

    // ---- drive a frame onto rxd_tb with an arbitrary bit period (in ns)
    task drive_frame(input [7:0] b, input integer bit_ns, input stop_level);
        integer i;
        begin
            rxd_tb = 0; #(bit_ns);
            for (i = 0; i < 8; i = i + 1) begin rxd_tb = b[i]; #(bit_ns); end
            rxd_tb = stop_level; #(bit_ns);
            rxd_tb = 1;
        end
    endtask

    // ---- TX timing measurement: edges are logged continuously
    integer t_fall = 0, t_rise = 0;
    always @(negedge txd) t_fall = $time;
    always @(posedge txd) t_rise = $time;

    task measure_tx(input [7:0] b);
        integer bit_ns;
        begin
            bit_ns = (baud_div + 1) * TCLK;
            send(b);
            repeat (12 * (baud_div + 1)) @(posedge clk);
            // 0x00: start bit + 8 data zeros = line low for 9 bit periods, then the stop bit
            check((t_rise - t_fall) == 9 * bit_ns, "TX timing: 0x00 low for 9 bit periods");
        end
    endtask

    integer i, k;
    reg [7:0] lfsr;
    initial begin
        $dumpfile("tb_uart_core.vcd");
        $dumpvars(0, tb_uart_core);

        // ---------------- reset
        #(5*TCLK); rst_n = 1; #(5*TCLK);
        check(tx_ready == 1 && txd == 1, "idle after reset: tx_ready=1, txd=1");
        check(rx_valid == 0,             "idle after reset: rx_valid=0");

        // ---------------- loopback, directed patterns, three divisors
        for (k = 0; k < 3; k = k + 1) begin
            baud_div = (k == 0) ? 16'd3 : (k == 1) ? 16'd7 : 16'd16;
            loop_byte(8'h00); loop_byte(8'hFF); loop_byte(8'h55);
            loop_byte(8'hAA); loop_byte(8'hA5); loop_byte(8'h01); loop_byte(8'h80);
        end

        // ---------------- loopback, pseudo-random stream
        baud_div = 16'd5;
        lfsr = 8'hB7;
        for (i = 0; i < 64; i = i + 1) begin
            lfsr = {lfsr[6:0], lfsr[7] ^ lfsr[5] ^ lfsr[4] ^ lfsr[3]};
            loop_byte(lfsr);
        end

        // ---------------- back-to-back TX: ready must drop, no gap corruption
        baud_div = 16'd4;
        begin : b2b
            integer n0;
            n0 = rx_count;
            send(8'h3C);
            @(posedge clk);
            check(tx_ready == 0, "tx_ready low while busy");
            send(8'hC3);                 // waits for ready
            repeat (12 * (baud_div + 1)) @(posedge clk);
            check(rx_count == n0 + 2, "back-to-back: two frames received");
            check(rx_last == 8'hC3,   "back-to-back: second byte correct");
        end

        // ---------------- TX frame timing
        baud_div = 16'd9;
        measure_tx(8'h00);

        // ---------------- RX from external driver, nominal and +-3 % clock error
        loopback = 0;
        baud_div = 16'd15;                            // 16 clk/bit = 320 ns
        begin : ext
            integer n0, nom;
            nom = (baud_div + 1) * TCLK;
            n0 = rx_count;
            drive_frame(8'h96, nom, 1);       repeat (4) @(posedge clk);
            check(rx_count == n0 + 1 && rx_last == 8'h96 && !rx_last_err, "RX nominal");
            drive_frame(8'h69, nom * 103 / 100, 1); repeat (4) @(posedge clk);
            check(rx_count == n0 + 2 && rx_last == 8'h69 && !rx_last_err, "RX +3% bit period");
            drive_frame(8'hE1, nom * 97 / 100, 1);  repeat (4) @(posedge clk);
            check(rx_count == n0 + 3 && rx_last == 8'hE1 && !rx_last_err, "RX -3% bit period");

            // ---- framing error (stop bit low), then recovery
            drive_frame(8'h5A, nom, 0);       repeat (4) @(posedge clk);
            check(rx_count == n0 + 4 && rx_last_err == 1, "framing error flagged");
            #(2*nom);
            drive_frame(8'hC4, nom, 1);       repeat (4) @(posedge clk);
            check(rx_count == n0 + 5 && rx_last == 8'hC4 && !rx_last_err, "recovers after framing error");

            // ---- long break: line held low must not generate a stream of frames
            rxd_tb = 0; #(30*nom); rxd_tb = 1; #(4*nom);
            check(rx_count <= n0 + 6, "break produces at most one frame");

            // ---- short glitch (< half bit) is rejected
            n0 = rx_count;
            rxd_tb = 0; #(nom/4); rxd_tb = 1; #(15*nom);
            check(rx_count == n0, "glitch rejected");
        end

        // ---------------- reset mid-transfer
        loopback = 1; baud_div = 16'd7;
        send(8'hF0);
        repeat (20) @(posedge clk);
        rst_n = 0; #(3*TCLK); rst_n = 1; #(3*TCLK);
        check(tx_ready == 1 && txd == 1, "async reset aborts TX");

        $display("----------------------------------------");
        if (errors == 0) $display("TB PASSED: %0d checks", checks);
        else             $display("TB FAILED: %0d of %0d checks failed", errors, checks);
        $finish;
    end

    // watchdog
    initial begin #50_000_000; $display("TB TIMEOUT"); $finish; end
endmodule
