module palette (
    input  wire [3:0] idx,
    input  wire       active,
    output wire [3:0] r,
    output wire [3:0] g,
    output wire [3:0] b
);

function [11:0] get_color;
    input [3:0] idx;
    input active;
    begin
        if (!active) begin
            get_color = 12'h000;
        end
        else begin
            case (idx)
                4'h0: get_color = 12'h000;
                4'h1: get_color = 12'h00A;
                4'h2: get_color = 12'h0A0;
                4'h3: get_color = 12'h0AA;
                4'h4: get_color = 12'hA00;
                4'h5: get_color = 12'hA0A;
                4'h6: get_color = 12'hA50;
                4'h7: get_color = 12'hAAA;
                4'h8: get_color = 12'h555;
                4'h9: get_color = 12'h55F;
                4'hA: get_color = 12'h5F5;
                4'hB: get_color = 12'h5FF;
                4'hC: get_color = 12'hF55;
                4'hD: get_color = 12'hF5F;
                4'hE: get_color = 12'hFF5;
                4'hF: get_color = 12'hFFF;
                default: get_color = 12'h000;
            endcase
        end
    end
endfunction

assign {r, g, b} = get_color(idx, active);

endmodule
