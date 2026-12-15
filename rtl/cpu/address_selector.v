module address_selector (
    input  wire [4:0]  address_select,
    input  wire [1:0]  bus_select,
    input  wire        stack_cache_slot,
    input  wire [31:0] pc,
    input  wire [31:0] sp,
    input  wire [31:0] fp,
    input  wire [31:0] hp,
    input  wire [31:0] gb,
    input  wire [31:0] env,
    input  wire [31:0] tos,
    input  wire [31:0] nos,
    input  wire [31:0] r0,
    input  wire [7:0]  loop_n,
    input  wire [7:0]  byte2,
    input  wire [15:0] imm16,

    output reg  [31:0] address
);

    wire [31:0] ptr_tos = tos & 32'hFFFFFFF8;
    wire [31:0] ptr_nos = nos & 32'hFFFFFFF8;
    wire [31:0] ptr_r0  = r0  & 32'hFFFFFFF8;
    wire [31:0] ptr_env = env & 32'hFFFFFFF8;

    always @(*) begin
        address = 0;
        case (bus_select)
            0: address = pc;
            1: address = stack_cache_slot ? sp-8 : sp-4;
            2: begin case(address_select)
                 0: address = sp      -12  +0        ;
                 1: address = sp       -4  -4*byte2  ;
                 2: address = sp       -4  +0        ;
                 3: address = sp       +0  +0        ;
                 4: address = sp       +4  +0        ;
                 5: address = sp       +8  +0        ;
                 6: address = sp      +12  +0        ;
                 7: address = fp       +0  +0        ;
                 8: address = fp       +4  +0        ;
                 9: address = fp       +8  +0        ;
                10: address = fp      +12  +0        ;
                11: address = fp      +16  +4*byte2  ;
                12: address = fp      +16  +4*loop_n ;
                13: address = fp       -4  -4*byte2  ;
                14: address = fp       -4  -(tos>>1) ;
                15: address = gb       +0  +4*imm16  ;
                16: address = 0        +0  +imm16    ;
                17: address = tos      +0  +0        ;
                18: address = nos      +0  +0        ;
                19: address = hp       +0  +0        ;
                20: address = hp       +4  +0        ;
                21: address = ptr_tos  +0  +0        ;
                22: address = ptr_tos  +4  +0        ;
                23: address = ptr_nos  +0  +0        ;
                24: address = ptr_nos  +4  +0        ;
                25: address = ptr_nos  +4  +(tos>>1) ;
                26: address = ptr_r0   +0  +0        ;
                27: address = ptr_r0   +4  +(nos>>1) ;
                28: address = ptr_env  +4  +4*byte2  ;
                default: ;
            endcase end
            default: ;
        endcase
    end

endmodule
