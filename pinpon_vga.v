`timescale 1ns / 1ps

module pinpon_vga(
    input clk,
    input rst,
    input hit_r,
    input hit_l,
    output hsync,
    output vsync,
    output [3:0] vga_r,
    output [3:0] vga_g,
    output [3:0] vga_b,
	output [3:0] win_r_w, win_l_w
);
    wire ball_tick;
    wire vga_clk;
    wire hit_l_b, hit_r_b;
    wire [1:0] game_state_w;
    wire [9:0] circle_x_w;
    wire [9:0] circle_y_w;

    button U001(
        .click(hit_l_b),
        .btn(hit_l),
        .clk(clk),
        .rst(rst)
    );
    button U010(
        .click(hit_r_b),
        .btn(hit_r),
        .clk(clk),
        .rst(rst)
    );
    division u0(
        .clk(clk),
        .rst(rst),
        .ball_tick(ball_tick)
    );
    division2 U2(
        .rst(rst),
        .vga_clk(vga_clk),
        .clk(clk)
    );
    location_controler u1(
        .clk(clk),
        .ball_tick(ball_tick),
        .rst(rst),
        .hit_r(hit_r_b),
        .hit_l(hit_l_b),
        .game_state(game_state_w),
        .circle_x(circle_x_w),
        .circle_y(circle_y_w),
        .win_r(win_r_w),
        .win_l(win_l_w)
    );
    vga U8(
        .clk(vga_clk),
        .rst(rst),
        .circle_x(circle_x_w),
        .circle_y(circle_y_w),
		.game_state(game_state_w),
        .hsync(hsync),
        .vsync(vsync),
        .vga_r(vga_r),
        .vga_g(vga_g),
        .vga_b(vga_b)
    );
endmodule



module division2(
	input clk,rst,
	output vga_clk
	);
	reg [27:0]cnt;
	assign vga_clk=cnt[1];///////////////////
	always@(posedge clk or posedge rst)begin
		if(rst)begin
			cnt<=28'd0;
		end
		else begin
			cnt <= cnt+28'd1;
		end
	end
endmodule



module location_controler(
    input clk,
    input ball_tick,
    input rst,
    input hit_r,
    input hit_l,
    output reg [1:0] game_state,
	output reg [9:0] circle_x,
    output reg [9:0] circle_y,
    output reg [3:0] win_r,win_l
);
    localparam PLAY = 2'd0;
    localparam WAIT = 2'd1;
    reg win;
	reg direction_x_way,direction_y_way;//0+//1-//
    reg [4:0] direction_x,direction_y;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
			direction_x_way <= 1'b0;
			direction_y_way <= 1'b1;
            direction_x <= 5'd2;
			direction_y <= 5'd1;
            circle_x <=10'd0;
			circle_y <=10'd0;
            win <= 1'b0;
            game_state <= WAIT;
            win_r <= 4'd0;
            win_l <= 4'd0;
        end
        else begin
            case (game_state)
                PLAY: begin
                    if(circle_x > 10'd144 && circle_x<=10'd200)begin
						if (hit_l)begin
                            direction_x_way <= 1'b0;
                        end
                        else begin
							direction_x_way<=direction_x_way;
                        end
					end
					else if(circle_x < 10'd784 && circle_x>=10'd728)begin
						if (hit_r) begin
                            direction_x_way <= 1'b1;
                        end
                        else begin
							direction_x_way<=direction_x_way;
                        end
					end
					else if(circle_x <= 10'd144) begin
						win <= 1'b1;
						win_r <= win_r + 4'd1;
						game_state <= WAIT;
					end
					else if(circle_x >= 10'd784) begin
						win <= 1'b0;
						win_l <= win_l + 4'd1;
						game_state <= WAIT;
					end
					else begin
						if(direction_x_way==1)begin
							if (hit_l) begin
								win <= 1'b1;
								win_r <= win_r + 4'd1;
								game_state <= WAIT;
							end
							else begin
								direction_x_way<=direction_x_way;
							end
						end
						else begin
							if(hit_r)begin
								win <= 1'b0;
								win_l <= win_l + 4'd1;
								game_state <= WAIT;
							end
							else begin
								direction_x_way<=direction_x_way;
							end
						end
					end
					if(ball_tick)begin
						if(circle_y >= 10'd495)begin
							direction_y_way <= 1'b0;
						end
						else if(circle_y <= 10'd55)begin
							direction_y_way <= 1'b1;
						end
						else begin
							direction_y_way<= direction_y_way;
						end
						
						if(direction_x_way==0)begin//往右邊
							circle_x <= circle_x + direction_x;
						end
						else begin
							circle_x <= circle_x - direction_x;
						end
						if(direction_y_way==1)begin
							circle_y <= circle_y + direction_y;
						end
						else begin
							circle_y <= circle_y - direction_y;
						end
					end
					else begin
						circle_x<=circle_x;
						circle_y<=circle_y;
						direction_y_way<=direction_y_way;
					end
                end
                WAIT: begin
                    if ((win == 1'b0) && hit_l) begin
						game_state <= PLAY;
						circle_x <= 10'd200;
						circle_y <= 10'd275;
						direction_x <= 5'd2;
						direction_y <= 5'd1;
						direction_x_way <= 1'b0;
						direction_y_way <= 1'b1;
					end
					else if ((win == 1'b1) && hit_r) begin
						game_state <= PLAY;
						circle_x <= 10'd728;
						circle_y <= 10'd275;
						direction_x <= 5'd2;
						direction_y <= 5'd1;
						direction_x_way <= 1'b1;
						direction_y_way <= 1'b1;
					end
                end
                default: begin
                    game_state <= PLAY;
                    circle_x <=10'd464;
					circle_y <=10'd275;
                    direction_x <= 5'd2;
					direction_y <= 5'd1;
					direction_x_way <= 1'b0;
					direction_y_way <= 1'b1;
                end
            endcase
        end
    end

endmodule


module division(
    input clk,
    input rst,
    output reg ball_tick
);
    reg [20:0] cnt;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            cnt <= 21'd0;
            ball_tick <= 1'b0;
        end
        else begin
            ball_tick <= 1'b0;
            if (cnt == 21'd699999) begin
                cnt <= 21'd0;
                ball_tick <= 1'b1;
            end
            else begin
                cnt <= cnt + 21'd1;
            end
        end
    end
endmodule

module vga(
    input clk,
    input rst,
    input [9:0] circle_x,
    input [9:0] circle_y,
	input [1:0] game_state,
    output hsync,
    output vsync,
    output reg [3:0] vga_r,
    output reg [3:0] vga_g,
    output reg [3:0] vga_b
);

    parameter H_SYNC=96,
		H_SYNC_BACK_Porch=48,
		H_SYNC_ADDERSSABLE_VIDEO=640,
		H_SYNC_FRONT_PORCH=16,
		H_SYNC_PERIOD=H_SYNC+H_SYNC_ADDERSSABLE_VIDEO+H_SYNC_BACK_Porch+H_SYNC_FRONT_PORCH;
		
	parameter V_SYNC=2,
		V_SYNC_BACK_Porch=33,
		V_SYNC_ADDERSSABLE_VIDEO=480,
		V_SYNC_FRONT_PORCH=10,
		V_SYNC_PERIOD=V_SYNC+V_SYNC_ADDERSSABLE_VIDEO+V_SYNC_BACK_Porch+V_SYNC_FRONT_PORCH;

    reg [9:0] h_counter;
    reg [9:0] v_counter;
    wire valid_flag;
    wire [9:0] pixel_x;
    wire [9:0] pixel_y;
    wire [9:0] circle_dx, circle_dy;
    wire [20:0] distance_circle;

    assign pixel_x = h_counter;
    assign pixel_y = v_counter;

    assign circle_dx = (circle_x > pixel_x) ?
                       (circle_x - pixel_x) : (pixel_x - circle_x);

    assign circle_dy = (circle_y > pixel_y) ?
                       (circle_y - pixel_y) : (pixel_y - circle_y);

    assign distance_circle =
        circle_dx * circle_dx + circle_dy * circle_dy;

    

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            h_counter <= 10'd0;
        end
        else if (h_counter == H_SYNC_PERIOD - 1) begin
            h_counter <= 10'd0;
        end
        else begin
            h_counter <= h_counter + 10'd1;
        end
    end

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            v_counter <= 10'd0;
        end
        else if ((h_counter == H_SYNC_PERIOD - 1) &&
                 (v_counter == V_SYNC_PERIOD - 1)) begin
            v_counter <= 10'd0;
        end
        else if (h_counter == H_SYNC_PERIOD - 1) begin
            v_counter <= v_counter + 10'd1;
        end
    end

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            vga_r <= 4'h0;
            vga_g <= 4'h0;
            vga_b <= 4'h0;
        end
        else if (valid_flag) begin
			if(game_state==0)begin
				if ((distance_circle <= 21'd400) &&
						(distance_circle >= 21'd289)) begin
					vga_r <= 4'hf;
					vga_g <= 4'h0;
					vga_b <= 4'h0;
				end
				else begin
					if(h_counter<=10'd200 || h_counter>=10'd728)begin
						vga_r <= 4'h3;
						vga_g <= 4'h3;
						vga_b <= 4'hf;
					end
					else begin
						vga_r <= 4'h0;
						vga_g <= 4'h0;
						vga_b <= 4'h0;
					end
				end
			end
			else if(game_state==1)begin
				if (distance_circle <= 21'd400) begin
					vga_r <= 4'hf;
					vga_g <= 4'h0;
					vga_b <= 4'h0;
				end
				else begin
					if(h_counter<=10'd200 || h_counter>=10'd728)begin
						vga_r <= 4'h3;
						vga_g <= 4'h3;
						vga_b <= 4'hf;
					end
					else begin
						vga_r <= 4'h0;
						vga_g <= 4'h0;
						vga_b <= 4'h0;
					end
				end
			end
			else begin
				vga_r <= 4'h0;
				vga_g <= 4'h0;
				vga_b <= 4'h0;
			end
        end
        else begin
            vga_r <= 4'h0;
            vga_g <= 4'h0;
            vga_b <= 4'h0;
        end
    end

    assign hsync = (h_counter < H_SYNC) ? 1'b0 : 1'b1;
    assign vsync = (v_counter < V_SYNC) ? 1'b0 : 1'b1;

    assign valid_flag =
        (h_counter >= H_SYNC + H_SYNC_BACK_Porch) &&
        (h_counter < H_SYNC + H_SYNC_BACK_Porch +
                     H_SYNC_ADDERSSABLE_VIDEO) &&
        (v_counter >= V_SYNC + V_SYNC_BACK_Porch) &&
        (v_counter < V_SYNC + V_SYNC_BACK_Porch +
                     V_SYNC_ADDERSSABLE_VIDEO);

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
				if(decnt<24'd499999)begin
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
	assign click=sig;
endmodule
