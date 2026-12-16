# FPGA LED 乒乓球遊戲（pinpom_weeee）技術說明

## 1. 專題概述

本設計使用 Verilog HDL 實作雙人 LED 乒乓球遊戲。球體不是以 VGA 圓形圖案呈現，而是以 8-bit LED 的亮燈位置表示球體所在位置；玩家透過左右按鈕在球抵達端點時擊球，成功時球體反向移動，未能及時擊球則由對方得分。

VGA 部分則依照左右玩家的分數及遊戲狀態，將畫面分成上、下兩個區域，以黃色與藍色區塊呈現分數進度，並在等待發球時以紫色顯示未填滿的區域。

主要模組如下：

- `pinpom_weeee`：頂層模組，連接所有子模組。
- `button`：按鈕消彈跳。
- `division`：產生球體移動觸發訊號 `ball_tick`。
- `division2`：產生 VGA 時脈 `vga_clk`。
- `location_controler`：遊戲核心，控制 LED 球體、移動方向、逾時、分數與遊戲狀態。
- `vga`：產生 VGA 同步訊號，並依照分數及遊戲狀態繪製畫面。

> 本文件以使用者提供的 RTL 程式為依據，說明程式目前實際執行的條件與訊號行為。若系統時脈不是 100 MHz，以下以 100 MHz 計算的時間數值需依實際時脈重新換算。

---

## 2. 系統整體架構

```text
                         pinpom_weeee
                               |
       +-----------------------+-----------------------+
       |                       |                       |
   button × 2               division                division2
       |                       |                       |
 hit_l_b / hit_r_b          ball_tick                vga_clk
       |                       |                       |
       +-----------------------v                       |
                       location_controler              |
                       |       |       |                |
                    led_ball  win_r   win_l             |
                       |       |       |                |
                       +-------+-------+----------------v
                                         vga
                                          |
                              hsync / vsync / RGB
```

### 2.1 頂層輸入與輸出

| 訊號 | 方向 | 功能 |
|---|---|---|
| `clk` | Input | FPGA 系統時脈 |
| `rst` | Input | 高有效非同步重置 |
| `hit_r` | Input | 右側玩家實體按鈕 |
| `hit_l` | Input | 左側玩家實體按鈕 |
| `led_ball[7:0]` | Output | 8 顆 LED 顯示球體位置 |
| `hsync` | Output | VGA 水平同步訊號 |
| `vsync` | Output | VGA 垂直同步訊號 |
| `vga_r[3:0]` | Output | VGA 紅色通道 |
| `vga_g[3:0]` | Output | VGA 綠色通道 |
| `vga_b[3:0]` | Output | VGA 藍色通道 |

### 2.2 主要內部訊號

| 訊號 | 功能 |
|---|---|
| `ball_tick` | 每隔固定時間產生一個 clock 的高電位，觸發 LED 球體移動 |
| `vga_clk` | VGA 掃描時脈 |
| `hit_l_b` | 左側按鈕消彈跳後的訊號 |
| `hit_r_b` | 右側按鈕消彈跳後的訊號 |
| `game_state_w` | 遊戲狀態，連接 `location_controler` 與 `vga` |
| `win_r` | 右側玩家分數 |
| `win_l` | 左側玩家分數 |

---

## 3. 時脈控制模組

本設計有兩個不同用途的時脈控制模組：`division` 控制 LED 球體移動頻率，`division2` 提供 VGA 掃描時脈。

### 3.1 `division`：球體移動觸發訊號

#### 功能

`division` 使用 26-bit 計數器 `cnt`。每個 `clk` 上升緣，計數器加一；當計數器到達 `49,999,999` 時，計數器歸零，並將 `ball_tick` 設為 1。

```verilog
if (cnt == 26'd49999999) begin
    cnt <= 26'd0;
    ball_tick <= 1'b1;
end
```

其他時脈週期會將 `ball_tick` 設為 0，所以 `ball_tick` 是一個週期性的一拍脈波。

#### 時間計算

計數器從 0 數到 49,999,999，總共經過 50,000,000 個系統時脈週期。

若 `clk = 100 MHz`：

\[
T_{tick}=\frac{50,000,000}{100,000,000}=0.5\text{ s}
\]

因此：

- 每 0.5 秒產生一次 `ball_tick`。
- `ball_tick` 頻率為 2 Hz。
- LED 球體每 0.5 秒移動一格。

若 FPGA 系統時脈不是 100 MHz，實際移動週期也會不同。

### 3.2 `division2`：VGA 時脈

`division2` 使用 28-bit 計數器：

```verilog
reg [27:0] cnt;
assign vga_clk = cnt[1];
```

計數器每個 `clk` 上升緣加一，`vga_clk` 直接取計數器的 bit 1。

計數器 bit 1 每 4 個輸入 clock 完成一個完整週期，因此：

\[
f_{vga}=\frac{f_{clk}}{4}
\]

若系統時脈為 100 MHz：

\[
f_{vga}=25\text{ MHz}
\]

這個訊號送到 `vga` 模組，作為水平與垂直掃描計數器的時脈。

### 3.3 兩個時脈模組的差異

| 模組 | 輸出 | 用途 |
|---|---|---|
| `division` | `ball_tick` | 控制 LED 球體每隔多久移動一格 |
| `division2` | `vga_clk` | 控制 VGA 畫面像素掃描 |

---

## 4. 遊戲核心：`location_controler`

`location_controler` 是遊戲主要控制模組，負責：

1. 儲存目前 LED 球體位置。
2. 控制球體向左或向右移動。
3. 判斷球體是否抵達左右端點。
4. 偵測玩家是否在端點成功擊球。
5. 計算端點等待時間，判斷是否逾時。
6. 更新雙方分數。
7. 在回合結束後等待下一位玩家發球。

### 4.1 遊戲狀態

程式定義兩個狀態：

```verilog
localparam PLAY = 2'd0;
localparam WAIT = 2'd1;
```

| 狀態 | 編碼 | 功能 |
|---|---:|---|
| `PLAY` | `2'd0` | 球體移動及玩家擊球判斷 |
| `WAIT` | `2'd1` | 回合結束後等待下一位玩家發球 |

重置時，程式設定：

```verilog
direction <= 1'b0;
led_ball <= 8'b00100000;
win <= 1'b0;
good_hit_counter <= 26'd0;
game_state <= PLAY;
win_r <= 4'd0;
win_l <= 4'd0;
```

也就是：

- LED 初始亮起 bit 5（由右往左編號時為第 5 位，數值 `00100000`）。
- 初始方向為 `direction = 0`。
- 初始遊戲狀態為 `PLAY`。
- 雙方分數歸零。
- 逾時計數器歸零。

**注意：** 此程式重置後直接進入 `PLAY`，並不是先進入 `WAIT`。

### 4.2 LED 球體位置與方向

球體位置由 8-bit 暫存器 `led_ball` 表示。正常情況下，只有一個 bit 為 1，代表球體目前所在的 LED。

例如：

| `led_ball` | 亮起位置 |
|---|---|
| `00000001` | bit 0，右側端點 |
| `00000010` | bit 1 |
| `00000100` | bit 2 |
| `00001000` | bit 3 |
| `00010000` | bit 4 |
| `00100000` | bit 5，重置初始位置 |
| `01000000` | bit 6 |
| `10000000` | bit 7，左側端點 |

方向由 `direction` 控制：

| `direction` | 移動方式 | LED 位移運算 |
|---:|---|---|
| 0 | 朝 bit 0／右側移動 | `led_ball >> 1` |
| 1 | 朝 bit 7／左側移動 | `led_ball << 1` |

當 `ball_tick` 為 1 時，LED 才會移動一格。

### 4.3 球體向右移動（`direction == 0`）

當方向為 0，程式將球體往 bit 0 移動：

```verilog
if (ball_tick)
    led_ball <= led_ball >> 1;
```

例如：

```text
00100000
    ↓
00010000
    ↓
00001000
    ↓
00000100
    ↓
00000010
    ↓
00000001
```

當 `led_ball == 8'b00000001` 時，代表球體已抵達右側端點。此時程式不再繼續右移，而是等待右側玩家按下 `hit_r`。

### 4.4 球體向左移動（`direction == 1`）

當方向為 1，程式將球體往 bit 7 移動：

```verilog
if (ball_tick)
    led_ball <= led_ball << 1;
```

例如：

```text
00000001
    ↓
00000010
    ↓
00000100
    ↓
00001000
    ↓
00010000
    ↓
00100000
    ↓
01000000
    ↓
10000000
```

當 `led_ball == 8'b10000000` 時，代表球體已抵達左側端點，程式會等待左側玩家按下 `hit_l`。

---

## 5. 玩家擊球與逾時判斷

### 5.1 逾時計數器 `good_hit_counter`

程式宣告：

```verilog
localparam [25:0] TIMEOUT_COUNT = 26'd49999999;
reg [25:0] good_hit_counter;
```

這個計數器用來計算球體抵達端點後，玩家等待擊球的時間。

在端點位置：

- 玩家按下正確按鈕：計數器歸零，球體反向。
- 玩家沒有按下正確按鈕：計數器每個系統 clock 加一。
- 計數器達到逾時門檻：判定該玩家未及時擊球，對方得分並進入 `WAIT`。

逾時判斷條件為：

```verilog
good_hit_counter >= TIMEOUT_COUNT - 1'b1
```

若系統時脈為 100 MHz，計數約為 50,000,000 個 clock，時間約為 0.5 秒。

**重要差異：** `good_hit_counter` 是在端點等待期間以系統時脈計數，不是依照 `ball_tick` 計數。因此逾時時間與球體每 0.5 秒移動一格的計時器是兩個不同的計數機制。

### 5.2 右側玩家擊球

當球體向右移動並抵達 bit 0：

```verilog
if (led_ball == 8'b00000001) begin
    if (hit_r) begin
        direction <= 1'b1;
        good_hit_counter <= 26'd0;
    end
```

如果右側玩家在端點按下 `hit_r`：

1. `direction` 改為 1。
2. `good_hit_counter` 歸零。
3. 球體在下一次 `ball_tick` 時開始向左移動。

如果玩家沒有按下按鈕，計數器就會持續累加。

當逾時條件成立：

```verilog
win <= 1'b0;
win_l <= win_l + 4'd1;
game_state <= WAIT;
led_ball <= 8'b10000000;
direction <= 1'b1;
good_hit_counter <= 26'd0;
```

代表右側玩家未能及時擊球，因此左側玩家得分，遊戲進入等待狀態，LED 位置被設定到 bit 7。

### 5.3 左側玩家擊球

當球體向左移動並抵達 bit 7：

```verilog
if (led_ball == 8'b10000000) begin
    if (hit_l) begin
        direction <= 1'b0;
        good_hit_counter <= 26'd0;
    end
```

如果左側玩家在端點按下 `hit_l`：

1. `direction` 改為 0。
2. `good_hit_counter` 歸零。
3. 球體在下一次 `ball_tick` 時開始向右移動。

如果玩家沒有及時擊球，逾時後執行：

```verilog
win <= 1'b1;
win_r <= win_r + 4'd1;
game_state <= WAIT;
led_ball <= 8'b00000001;
direction <= 1'b0;
good_hit_counter <= 26'd0;
```

代表左側玩家未能及時擊球，右側玩家得分，並進入等待狀態。

### 5.4 在錯誤位置按下按鈕

程式也會檢查玩家是否在球體尚未抵達自己端點時就按下按鈕。

#### 球體朝右移動時

當 `direction == 0`，但 `led_ball` 還不是 `00000001`：

- 如果右側玩家按下 `hit_r`，程式將左側玩家分數加一。
- `game_state` 進入 `WAIT`。
- LED 被設定為 `10000000`。
- `direction` 設定為 1。

#### 球體朝左移動時

當 `direction == 1`，但 `led_ball` 還不是 `10000000`：

- 如果左側玩家按下 `hit_l`，程式將右側玩家分數加一。
- `game_state` 進入 `WAIT`。
- LED 被設定為 `00000001`。
- `direction` 設定為 0。

因此，玩家必須等球體抵達自己的端點才能擊球；過早按下對應按鈕會造成失分。

### 5.5 分數與 `win` 旗標的關係

`win_r`、`win_l` 分別記錄右側及左側玩家的分數。`win` 則用來記錄得分結果，決定下一回合由誰發球。

| `win` | 上一回合得分者 | 下一回合等待發球者 |
|---:|---|---|
| 0 | 左側玩家 | 左側玩家 |
| 1 | 右側玩家 | 右側玩家 |

程式中的對應關係：

| 事件 | 分數更新 | `win` |
|---|---|---:|
| 球到右側 bit 0，右側未及時擊球 | `win_l + 1` | 0 |
| 球到左側 bit 7，左側未及時擊球 | `win_r + 1` | 1 |
| 球向右移動時，右側過早按鍵 | `win_l + 1` | 0 |
| 球向左移動時，左側過早按鍵 | `win_r + 1` | 1 |

### 5.6 WAIT 狀態與下一回合發球

當遊戲進入 `WAIT`：

```verilog
WAIT: begin
    good_hit_counter <= 26'd0;
```

系統停止正常的 LED 移動，等待上一回合得分者發球。

```verilog
if ((win == 1'b0) && hit_l) begin
    game_state <= PLAY;
    led_ball <= 8'b10000000;
    direction <= 1'b1;
end
else if ((win == 1'b1) && hit_r) begin
    game_state <= PLAY;
    led_ball <= 8'b00000001;
    direction <= 1'b0;
end
```

| `win` | 等待按鈕 | 新回合球體位置 | 新回合方向 |
|---:|---|---|---|
| 0 | `hit_l` | bit 7 | 向右 |
| 1 | `hit_r` | bit 0 | 向左 |

按下正確的按鈕後，遊戲回到 `PLAY`。

---

## 6. 按鈕消彈跳模組：`button`

### 6.1 消彈跳的目的

實體按鈕在按下或放開時，可能因機械接點震盪而短時間產生多次高低電位變化。若直接送進遊戲控制器，可能造成誤判。

因此，`button` 使用計數器，要求按鈕訊號持續為高電位一段時間後，才輸出有效訊號。

### 6.2 計數器運作

程式宣告：

```verilog
reg [23:0] decnt;
reg sig_dly, sig;
```

當 `btn == 1`：

- 若 `decnt < 499999`，計數器持續加一，`sig` 維持 0。
- 當計數器達到門檻後，`sig` 設為 1。
- 當 `btn == 0`，計數器歸零，`sig` 也歸零。

若系統時脈為 100 MHz：

\[
T=\frac{500000}{100,000,000}=5\text{ ms}
\]

也就是按鈕需要持續為高電位約 5 ms，才會被視為有效輸入。

### 6.3 輸出訊號

```verilog
assign click = sig;
```

頂層模組分別建立兩個 `button`：

- 左側：`hit_l` → `hit_l_b`
- 右側：`hit_r` → `hit_r_b`

`hit_l_b` 和 `hit_r_b` 再送進 `location_controler`。

**注意：** `click` 是消彈跳後的電位訊號，不是單次脈波。按鈕持續按住時，`click` 會持續為高電位，直到按鈕放開。雖然程式有宣告 `sig_dly` 並記錄 `sig` 的前一拍狀態，但沒有使用它產生上升緣脈波。

---

## 7. VGA 顯示模組：`vga`

此 VGA 模組不是繪製移動球體，而是將畫面分成上、下兩個區域，分別顯示左右玩家的分數進度。

### 7.1 VGA 時序參數

水平參數：

| 項目 | 數值 |
|---|---:|
| Horizontal Sync | 96 |
| Horizontal Back Porch | 48 |
| Horizontal Active Video | 630 |
| Horizontal Front Porch | 26 |
| Horizontal Total | 800 |

垂直參數：

| 項目 | 數值 |
|---|---:|
| Vertical Sync | 2 |
| Vertical Back Porch | 33 |
| Vertical Active Video | 480 |
| Vertical Front Porch | 10 |
| Vertical Total | 525 |

因此：

\[
H_{total}=96+48+630+26=800
\]

\[
V_{total}=2+33+480+10=525
\]

程式使用 800 × 525 的總掃描範圍，其中設定的有效顯示尺寸為 630 × 480。

另外，`V_SYNC_ADDERSSABLE_VIDEO_1 = 240` 是程式中宣告的參數，用來區分上下半部的 240 行，但實際上下區域判斷直接使用常數 240；此參數本身沒有被引用。

### 7.2 水平掃描計數器

`h_counter` 範圍為 0～799。

```verilog
if (h_counter == H_SYNC_PERIOD-1)
    h_counter <= 10'd0;
else
    h_counter <= h_counter + 10'd1;
```

每個 `vga_clk` 上升緣，水平計數器增加一。到達 799 後歸零，表示完成一條水平掃描線。

### 7.3 垂直掃描計數器

`v_counter` 範圍為 0～524。

只有當水平計數器到達 799 時，垂直計數器才增加一。當垂直計數器到達 524，且水平計數器也到達 799 時，垂直計數器歸零，開始下一張畫面。

因此：

- `h_counter` 表示目前掃描到哪一個水平位置。
- `v_counter` 表示目前掃描到哪一條水平線。

### 7.4 VGA 同步訊號

程式使用：

```verilog
assign hsync = (h_counter <= H_SYNC-1'b1) ? 1'b1 : 1'b0;
assign vsync = (v_counter <= V_SYNC-1'b1) ? 1'b1 : 1'b0;
```

依照 RTL：

- `h_counter` 為 0～95 時，`hsync = 1`。
- `v_counter` 為 0～1 時，`vsync = 1`。
- 其他時間同步訊號為 0。

也就是程式設定為高電位有效的同步脈波。實際顯示器是否能正常同步，仍需確認顯示器與 VGA 時序所要求的同步極性。

### 7.5 有效顯示區域 `valid_flag`

程式定義：

```verilog
assign valid_flag =
    (h_counter >= (H_SYNC+H_SYNC_BACK_Porch)) &&
    (h_counter <= (H_SYNC+H_SYNC_BACK_Porch+H_SYNC_ADDERSSABLE_VIDEO)) &&
    (v_counter >= (V_SYNC+V_SYNC_BACK_Porch)) &&
    (v_counter <= (V_SYNC+V_SYNC_BACK_Porch+V_SYNC_ADDERSSABLE_VIDEO));
```

依照參數換算：

- 水平起點：96 + 48 = 144。
- 水平結束判斷：144 + 630 = 774。
- 垂直起點：2 + 33 = 35。
- 垂直結束判斷：35 + 480 = 515。

因此目前 RTL 的有效條件是：

- `h_counter`：144～774，包含兩端。
- `v_counter`：35～515，包含兩端。

由於使用 `<=`，實際判斷會比 630 × 480 多包含一個水平位置及一個垂直位置。若設計目標是嚴格的 630 × 480 像素，通常應將結束條件改成 `< 144+630` 與 `< 35+480`。

當 `valid_flag` 為 0，RGB 三個通道全部輸出 0，也就是黑色。

### 7.6 `go_mode`：將畫面切成六個區塊

`go_mode` 是 3-bit 組合邏輯訊號，根據 `h_counter` 判斷目前位於哪一個水平區塊。

程式以有效顯示起點 144 為基準，將水平範圍分成六段：

| `go_mode` | 水平計數器範圍 | 寬度 |
|---:|---|---:|
| 0 | 144～247 | 104 |
| 1 | 248～352 | 105 |
| 2 | 353～457 | 105 |
| 3 | 458～562 | 105 |
| 4 | 563～667 | 105 |
| 5 | 668～772 | 105 |
| 6 | 其他位置 | 不屬於上述六段 |

這六個區塊用來表示分數進度。`go_mode` 越大，代表目前掃描到越後面的區塊。

### 7.7 畫面上下半部與分數顯示

程式將畫面分為上下兩部分：

```verilog
else if (v_counter < V_SYNC + V_SYNC_BACK_Porch + 240)
```

換算為：

\[
2+33+240=275
\]

所以：

- 上半部：有效顯示起點至 `v_counter = 274`。
- 下半部：從 `v_counter = 275` 開始。

上半部使用 `state_fast`，下半部使用 `state_ref`。

在頂層模組中：

```verilog
.state_ref(win_r),
.state_fast(win_l)
```

因此：

- 上半部 `state_fast` 對應左側玩家分數 `win_l`。
- 下半部 `state_ref` 對應右側玩家分數 `win_r`。

### 7.8 上半部顏色判斷

上半部使用：

```verilog
if (state_fast >= go_mode)
```

若左側分數大於或等於目前區塊編號，該區塊顯示黃色：

```verilog
vga_r <= 4'hf;
vga_g <= 4'hf;
vga_b <= 4'h0;
```

也就是紅色與綠色全亮、藍色關閉。

若分數小於目前區塊編號：

- `game_state == 1`（WAIT）：顯示紫色。
- 其他狀態（PLAY）：顯示黑色。

### 7.9 下半部顏色判斷

下半部使用：

```verilog
if (state_ref >= go_mode)
```

若右側分數大於或等於目前區塊編號，顯示藍色：

```verilog
vga_r <= 4'h0;
vga_g <= 4'h0;
vga_b <= 4'hf;
```

若分數小於目前區塊編號：

- `game_state == 1`（WAIT）：顯示紫色。
- 其他狀態（PLAY）：顯示黑色。

### 7.10 VGA 顏色整理

| 顯示區域 | 判斷條件 | 顏色 |
|---|---|---|
| 有效區域以外 | `valid_flag == 0` | 黑色 |
| 上半部已達分數區塊 | `win_l >= go_mode` | 黃色 |
| 下半部已達分數區塊 | `win_r >= go_mode` | 藍色 |
| 尚未達分數區塊且 WAIT | `game_state == 1` | 紫色 |
| 尚未達分數區塊且 PLAY | `game_state != 1` | 黑色 |

例如左側玩家分數為 3 時，上半部中 `go_mode` 為 0、1、2、3 的區塊會符合 `state_fast >= go_mode`，顯示黃色；更後面的區塊在 WAIT 時顯示紫色，在 PLAY 時顯示黑色。

右側玩家則以相同方式在下半部顯示藍色區塊。

**注意：** 由於程式使用 `>=`，分數為 0 時，`go_mode == 0` 的第一個區塊也會被判定為已達分數條件。因此畫面區塊數量並不是單純的「亮起數量等於分數」；實際上分數 0 也會符合第一段。

---

## 8. 完整遊戲運作流程

1. **系統重置**：清除分數與逾時計數器，LED 設為 `00100000`，方向設為 0，遊戲進入 `PLAY`。
2. **LED 球體向右移動**：每次 `ball_tick` 到來，LED 右移一格。
3. **抵達右側端點**：當 LED 為 `00000001`，等待右側玩家按下 `hit_r`。
4. **右側成功擊球**：方向改為 1，下一次 `ball_tick` 時 LED 開始向左移動。
5. **右側未及時擊球**：`good_hit_counter` 達到門檻後，左側玩家得分，遊戲進入 `WAIT`。
6. **LED 球體向左移動**：每次 `ball_tick` 到來，LED 左移一格。
7. **抵達左側端點**：當 LED 為 `10000000`，等待左側玩家按下 `hit_l`。
8. **左側成功擊球**：方向改為 0，下一次 `ball_tick` 時 LED 開始向右移動。
9. **左側未及時擊球**：逾時後右側玩家得分，遊戲進入 `WAIT`。
10. **等待下一回合**：依照 `win` 旗標等待得分玩家發球，按下正確按鈕後回到 `PLAY`。
11. **VGA 顯示**：VGA 持續掃描畫面，上半部依左側分數顯示黃色區塊，下半部依右側分數顯示藍色區塊，等待狀態下未達分數的區域顯示紫色。

---

## 9. 模組功能總整理

| 模組 | 主要功能 | 使用的設計概念 |
|---|---|---|
| `pinpom_weeee` | 整合各模組、連接輸入輸出 | 模組化設計 |
| `button` | 按鈕消彈跳 | 計數器、輸入訊號處理 |
| `division` | 產生 LED 移動觸發 | 計數器、週期脈波 |
| `division2` | 產生 VGA 時脈 | 計數器位元輸出 |
| `location_controler` | 控制 LED 球體、擊球、逾時、分數及回合 | FSM、移位運算、計數器 |
| `vga` | 顯示雙方分數與遊戲狀態 | VGA 時序、區塊判斷、RGB 輸出 |

---

## 10. RTL 設計檢查與注意事項

以下是依照目前貼出的 RTL 可直接看出的行為或潛在問題。

### 10.1 `division` 的移動週期與逾時週期

若系統時脈為 100 MHz：

- `division` 每 0.5 秒產生一次 `ball_tick`。
- `good_hit_counter` 在端點等待時每個系統 clock 計數，約 0.5 秒逾時。

兩者使用不同計數器，但時間門檻大致相同。

### 10.2 非端點按鍵分支存在非阻塞指定覆蓋問題

例如方向為 0、球體尚未到達 bit 0，且 `hit_r` 被按下時：

```verilog
if (hit_r) begin
    win <= 1'b0;
    win_l <= win_l + 4'd1;
    game_state <= WAIT;
    led_ball <= 8'b10000000;
    direction <= 1'b1;
    good_hit_counter <= 26'd0;
end

good_hit_counter <= 26'd0;

if (ball_tick)
    led_ball <= led_ball >> 1;
```

如果 `hit_r` 與 `ball_tick` 在同一個 clock 同時成立，後面的 `led_ball <= led_ball >> 1` 會覆蓋前面的 `led_ball <= 8'b10000000`。

方向為 1 的對稱分支也有相同問題。若希望失分時 LED 一定停在指定端點，應調整條件結構，避免同一個暫存器在同一個 always block 中被後面的非阻塞指定覆蓋。

### 10.3 `WAIT` 狀態下 LED 不會正常移動

`WAIT` 分支沒有使用 `ball_tick` 移動 LED。LED 位置由失分時的指定值保持，直到玩家按下發球按鈕，重新進入 `PLAY`。

### 10.4 `button` 輸出是持續電位

按鈕經過消彈跳後，按住期間 `click` 會持續為高電位，而不是只輸出一個 clock 的脈波。遊戲控制器因此可能在按鈕持續按住時持續讀到有效輸入。

### 10.5 分數為 4-bit

`win_r` 和 `win_l` 的範圍是 0～15。若分數加到 15 後再次增加，4-bit 暫存器會溢位回到 0。

### 10.6 VGA 有效區域的結束條件使用 `<=`

目前 `valid_flag` 的水平與垂直結束條件都使用小於等於，分別會包含額外的一個計數位置。若希望有效區域剛好為 630 × 480，應將結束條件改為嚴格小於。

### 10.7 `go_mode` 的最後一段與有效區域邊界

`go_mode` 的六個區塊最後一段結束於水平計數器 772；有效區域條件目前包含至 774。因此 773、774 會落在 `go_mode = 6` 的區域，仍可能參與分數比較。

### 10.8 VGA 同步極性

目前 `hsync` 與 `vsync` 在同步區間輸出高電位，其他時間輸出低電位。實際連接顯示器前，應確認目標顯示器及所採用 VGA 時序是否接受此極性。

### 10.9 `division2` 直接使用計數器位元作為 clock

`vga_clk = cnt[1]` 是由一般計數器輸出位元產生的衍生時脈。實際 FPGA 實作時，應確認時脈約束、時脈路由及相關設計規則。

### 10.10 `V_SYNC_ADDERSSABLE_VIDEO_1` 未被使用

程式宣告了 `V_SYNC_ADDERSSABLE_VIDEO_1 = 240`，但上下半部判斷直接使用常數 240。若希望參數化，應改成使用該參數。

---

## 11. 報告用系統功能介紹

本系統使用 Verilog HDL 設計雙人 LED 乒乓球遊戲，透過 FPGA 實現球體移動、玩家擊球、逾時判斷、分數計算及 VGA 畫面顯示。整體採用模組化設計，將按鈕輸入、球體移動控制、遊戲邏輯與 VGA 顯示分開處理。

在遊戲控制方面，系統使用 8-bit LED 表示球體位置，並透過 division 模組產生固定週期的 `ball_tick`，控制 LED 每次向左或向右移動一格。球體抵達左右端點時，系統會等待對應玩家按下擊球按鈕。若玩家成功擊球，控制器會改變移動方向，使 LED 球體反向移動；若玩家未能在指定時間內擊球，則由對方獲得分數，並將遊戲切換至 WAIT 狀態。

系統使用 `good_hit_counter` 計算球體抵達端點後的等待時間，當計數值達到設定門檻時，即判定玩家逾時。除此之外，程式也會判斷玩家是否在球體尚未抵達端點時提前按下按鈕，並依照遊戲方向進行失分處理。按鈕輸入在進入遊戲控制器前，會先經過 button 模組進行消彈跳，以降低機械式按鈕接點震盪造成的誤觸發。

在畫面顯示方面，系統利用 division2 產生 VGA 掃描時脈，再由 vga 模組產生水平及垂直同步訊號。畫面分為上、下兩個區域，分別依照左側及右側玩家的分數，將六個水平區塊顯示為黃色及藍色。當遊戲進入 WAIT 狀態時，尚未達到分數條件的區塊會顯示紫色；在 PLAY 狀態時則顯示黑色。

透過上述模組的配合，本系統完成以 LED 呈現球體移動、以按鈕進行雙人互動，以及以 VGA 顯示雙方分數與遊戲狀態的乒乓球遊戲。

---

## 12. 口頭報告時值得強調的三個設計

1. **LED 移位控制：** 使用 8-bit 暫存器搭配左移、右移運算，讓球體能夠在兩側玩家之間移動。
2. **擊球逾時機制：** 球抵達端點後，以 `good_hit_counter` 計算等待時間，並依照玩家是否及時按下按鈕決定反彈或失分。
3. **VGA 分數視覺化：** 將畫面分為上下兩個區域，分別以黃色與藍色區塊顯示雙方分數進度，並以紫色表示 WAIT 狀態下尚未達成的區塊。
