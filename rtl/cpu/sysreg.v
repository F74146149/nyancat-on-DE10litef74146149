module sysreg (
    input  wire        clock,
    input  wire        reset,
    input  wire [3:0]  sysreg_op,
    input  wire        commit,
    input  wire [31:0] fp_write_data,
    input  wire [31:0] env_write_data,
    input  wire [31:0] hp_write_data,
    input  wire [31:0] tos,

    output reg  [31:0] fp,
    output reg  [31:0] hp,
    output reg  [31:0] hl,
    output reg  [31:0] env,
    output reg  [31:0] gb
);

    always @(posedge clock) begin
        if (reset) begin
            fp <= 32'd0;
            hp <= 32'd0;
            hl <= 32'd0;
            env <= 32'd0;
            gb <= 32'd0;
        end
        else if (commit) begin
            if (sysreg_op == 1 || sysreg_op == 10 || sysreg_op == 11 || sysreg_op == 12)
                fp <= fp_write_data;

            if (sysreg_op == 2 || sysreg_op == 13 )
                hp <= hp_write_data;

            if (sysreg_op == 3)
                hl <= tos;

            if (sysreg_op == 4 || sysreg_op == 11 || sysreg_op == 12)
                env <= env_write_data;

            if (sysreg_op == 8)
                gb <= tos;
        end
    end
endmodule
