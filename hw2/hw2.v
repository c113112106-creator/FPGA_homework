`timescale 1ns / 1ps

module TOP_923_2(
	input clk,rst,
	input change,
	output led_go,
	output [3:0]seg7_outlect,
	output [7:0]seg7_out
);
	wire [7:0]frequency;
	wire duty,div,seg_clk,change_set;
	
	button U0(
		.click(change_set),
		.btn(change),
		.clk(clk),
		.rst(rst)
	);
	
	division U1(
		.rst(rst),
		.seg_clk(seg_clk),
		.clk(clk)
	);
	
	frequency_state U2(
		.clk(clk),
		.rst(rst),
		.state_ref(state_ref),
		.change_set(change_set),
		,frequency(frequency)
	);
	
	segcontrol U3(
		.rst(rst),
		.seg7_outlect(seg7_outlect),
		.seg7_out(seg7_out),
		.in1(state_ref),
		.in2(4'd0),
		.in3(frequency[7:4]),
		.in4(frequency[3:0]),
		.clk(seg_clk)
	);
	
	pwm U4(
		.clk(clk),
		.rst(rst),
		.pwm_out(led_go),
		.duty(duty)
	);
	
	duty_countrol U5(
		.clk(clk),
		.rst(rst),
		.duty(duty),
		.frequency(frequency)
	);
endmodule

module duty_countrol(
	input clk,
    input rst,
	input [7:0] frequency,
    output reg [7:0] duty
	);
	parameter lighter =1'd0,
			  darker  =1'd1;
	reg state;
	always @(posedge clk or posedge rst) begin
		if (rst) begin
            duty<=8'd255;
			state<=darker;
        end
        else begin
			case(state)
				darker:begin
					if (duty >=frequency)begin
						duty<=duty-frequency;
					end
					else begin
						duty<=8'd0;
						state<=lighter;
					end
				end
				lighter:begin
					if (duty<=8'd255-frequency)begin
						duty<=duty+frequency;
					end
					else begin
						state<=darker;
						duty<=8'd255;
					end
				end
				default:begin
					state<=state;
					duty<=duty;
				end
			endcase
		end
	end
endmodule

module pwm(
    input clk,
    input rst,
    input [7:0] duty,
    output reg pwm_out
	);
    reg [7:0] counter;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            counter <= 8'd0;
            pwm_out <= 1'b0;
        end
        else begin
            if (counter >= 8'd255)
                counter <= 8'd0;
            else
                counter <= counter + 1;

            if (counter < duty)
                pwm_out <= 1'b1;
            else
                pwm_out <= 1'b0;
        end
    end
endmodule

module division(
	input clk,rst,
	output seg_clk
	);
	reg [27:0]cnt;
	assign seg_clk=cnt[12];
	always@(posedge clk or posedge rst)begin
		if(rst)begin
			cnt<=28'd0;
		end
		else begin
			cnt <= cnt+28'd1;
		end
	end
endmodule

module button(
	input clk,rst,btn,
	output click
	);
	reg [23:0]decnt;
	reg sig_dly,sig;
	always@(posedge clk or posedge rst)begin
		if(rst)begin
			sig<=0;
			decnt<=0;
		end
		else begin
			if(btn==1'b1)begin
				if(decnt<24'h00000A)begin
					decnt<=decnt+24'd1;
					sig<=1'b0;
				end
				else begin
					decnt<=decnt;
					sig<=1'b1;
				end
			end
			else begin
				decnt<=24'd0;
				sig<=1'b0;
			end
		end
	end
	always@(posedge clk or posedge rst)begin
		if(rst)begin
			sig_dly<=1'b0;
		end
		else begin
			sig_dly<=sig;
		end
	end
	assign click=sig&~sig_dly;
endmodule

module segcontrol(
	input [3:0]in1,in2,in3,in4,
	input clk,rst,
	output reg[3:0]seg7_outlect,
	output reg[7:0]seg7_out
	);
	reg [3:0]display_value;
	always@(posedge clk or posedge rst)begin
		if(rst)begin
			seg7_outlect<=4'b0111;
		end
		else begin
			seg7_outlect<={seg7_outlect[2:0],seg7_outlect[3]};
		end
	end
	always@(*)begin
		case(seg7_outlect)
			4'b0111:begin
				display_value<=in1;
			end
			4'b1011:begin
				display_value<=in2;
			end
			4'b1101:begin
				display_value<=in3;
			end
			4'b1110:begin
				display_value<=in4;
			end
			default:begin
				display_value<=4'b0000;
			end
		endcase
	end
	
	always@(*)begin
		case(display_value)
			4'd0:begin
				seg7_out=8'b11000000;
			end
			4'd1:begin
				seg7_out=8'b11111001;
			end
			4'd2:begin
				seg7_out=8'b10100100;
			end
			4'd3:begin
				seg7_out=8'b10110000;
			end
			4'd4:begin
				seg7_out=8'b10011001;
			end
			4'd5:begin
				seg7_out=8'b10010010;
			end
			4'd6:begin
				seg7_out=8'b10000010;
			end
			4'd7:begin
				seg7_out=8'b11111000;
			end
			4'd8:begin
				seg7_out=8'b10000000;
			end
			4'd9:begin
				seg7_out=8'b10010000;
			end
			4'd10:begin
				seg7_out=8'b10001000;
			end
			4'd11:begin
				seg7_out=8'b10000011;
			end
			4'd12:begin
				seg7_out=8'b11000110;
			end
			4'd13:begin
				seg7_out=8'b10100001;
			end
			4'd14:begin
				seg7_out=8'b10000110;
			end
			4'd15:begin
				seg7_out=8'b10001110;
			end
			default:begin
				seg7_out=8'b11111111;
			end
		endcase
	end
endmodule
