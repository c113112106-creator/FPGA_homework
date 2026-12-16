`timescale 1ns / 1ps


module top_923(
	input rst,
    input clk,
    output [3:0] count1,
    output [8:0] count2
);
    wire enable;
	FSM U0(
		.clk(clk),
		.rst(rst),
		.count1(count1),
		.count2(count2),
		.enable(enable)
	);
	counter1 U1(
        .rst(rst),
        .clk(clk),
        .enable(enable),
        .count1(count1)
    );

    counter2 U2(
        .rst(rst),
        .clk(clk),
        .enable(enable),
        .count2(count2)
    );
endmodule

module FSM(
	input clk,rst,
	input [3:0] count1,
	input [8:0] count2,
	output reg enable
	);
	reg state;
	parameter   c1=1'd0,
				c2=1'd1;
	always@(posedge clk or posedge rst)begin
		if(rst)begin
			state<=1'd0;
			enable<=1;
		end
		else begin
			case(state)
				c1:begin
					if(count1 > 4'd6)begin
						state<=c2;
					end
					else begin
						enable<=1;
					end
				end
				c2:begin
					if(count2 < 9'd20)begin
						state<=c1;
					end
					else begin
						enable<=0;
					end
				end
				default:enable<=enable;
			endcase
		end
	end
endmodule

module counter1(
    input rst,
    input clk,
    input enable,
    output reg [3:0] count1
	);
	reg waits;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            count1 <= 4'b0000;
			waits<=0;
        end
        else begin
			if(enable == 0) begin
				count1 <= 4'b0000;
				waits<=0;
            end
            else begin
				if(waits==0)begin
					waits<=1;
					count1 <= 4'd0;
				end
				else begin
					count1 <= count1 + 1;
				end
            end
        end
    end

endmodule


module counter2(
    input rst,
    input clk,
    input enable,
    output reg [8:0] count2
	);
	reg waits;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            count2 <= 9'd253;
			waits<=0;
        end
        else begin
			if(enable == 1) begin
                count2 <= 9'd253;
				waits<=0;
            end
            else begin
				if(waits==0)begin
					waits<=1;
					count2 <= 9'd253;
				end
				else begin
					count2 <= count2 - 1;
				end
            end
        end
    end
endmodule
