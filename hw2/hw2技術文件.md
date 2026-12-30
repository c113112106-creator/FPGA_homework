# PWM LED 亮度與呼吸效果控制系統技術文件

## 1. 專案概述

本設計使用 Verilog HDL 實現一個可調整 LED 亮度變化速度與變化步階的 PWM
控制系統。使用者透過兩個按鍵 `change` 與
`change_fast`，分別切換亮度變化頻率設定及亮度變化速度設定。系統利用 PWM
訊號控制 LED 的平均輸出功率，使 LED
亮度由暗逐漸變亮，再由亮逐漸變暗，形成類似呼吸燈的效果。

整體電路主要由下列模組組成：

1.  `top_pwmgo`：頂層模組，負責連接按鍵、控制邏輯、PWM 及分頻模組。
2.  `button`：按鍵消彈跳與單次觸發訊號產生。
3.  `frequency_state`：依照 `change` 按鍵切換頻率設定。
4.  `light_fast`：依照 `change_fast` 切換亮度變化時脈的選擇，並產生
    `light_clk`。
5.  `duty_countrol`：控制 PWM duty 從 255 逐步下降至 0，再逐步上升至
    255。
6.  `pwm`：根據 duty 與計數器比較結果，產生 PWM 輸出。
7.  `division`：產生 VGA 分頻時脈；目前頂層的 VGA
    子模組被註解，因此此輸出沒有參與目前啟用的 LED 控制路徑。

本文件依照提供的 RTL
說明其原始功能與訊號關係，並列出實作時應留意的設計事項。

## 2. 整體電路架構

``` text
                         clk / rst
                             |
          +------------------+-------------------+
          |                  |                   |
          v                  v                   v
      +--------+         +--------+          +----------+
      | button |         | button |          | division |
      | change |         |change_fast        |          |
      +--------+         +--------+          +----------+
          |                  |                 vga_clk
     change_set        change_fast_set       (目前未使用)
          |                  |
          v                  v
 +----------------+    +----------------+
 | frequency_state|    |   light_fast   |
 +----------------+    +----------------+
       |       |           |        |
  state_ref frequency  state_fast light_clk
       |       |                    |
       |       |                    v
       |       |             +----------------+
       |       +------------>| duty_countrol  |
       |                     +----------------+
       |                              |
       |                            duty
       |                              |
       |                              v
       |                         +--------+
       +------------------------>|  pwm   |
                                 +--------+
                                      |
                                   led_go
```

系統主要操作流程：

1.  按鍵 `change` 經過 `button` 模組後產生 `change_set` 單次觸發訊號。
2.  `frequency_state` 接收到 `change_set` 後，切換
    `state_ref`，並依照狀態輸出 `frequency`。
3.  按鍵 `change_fast` 經過另一個 `button` 模組後產生
    `change_fast_set`。
4.  `light_fast` 接收到 `change_fast_set` 後切換 `state_fast`，並依照
    `state_ref` 與 `state_fast` 選擇 `countclk` 的某一個 bit，產生
    `light_clk`。
5.  `duty_countrol` 使用 `light_clk` 作為時脈，控制 `duty` 在 0 到 255
    之間逐步下降及上升。
6.  `pwm` 使用系統時脈 `clk`，依照 `duty` 產生 PWM 波形。
7.  PWM 輸出 `led_go`，控制 LED 的亮度。

## 3. Top Module：`top_pwmgo`

### 3.1 模組功能

`top_pwmgo`
是整體系統的頂層模組，負責連接兩個按鍵輸入、頻率狀態控制、亮度變化時脈控制、duty
更新及 PWM 輸出。

### 3.2 輸入與輸出介面

  訊號              位元數 功能
  --------------- -------- --------------------------
  `clk`                  1 系統時脈輸入
  `rst`                  1 重置訊號
  `change`               1 切換 `state_ref` 的按鍵
  `change_fast`          1 切換 `state_fast` 的按鍵
  `led_go`               1 PWM LED 控制輸出

程式中原本預留的 VGA 輸出埠已被註解，因此目前頂層只輸出 `led_go`。

### 3.3 子模組連接

-   `U0`、`U1`：分別處理 `change` 與 `change_fast` 按鍵。
-   `U2`：產生 `vga_clk`，但目前 VGA 模組已註解，`vga_clk` 沒有被使用。
-   `U3`：產生 `state_fast` 與 `light_clk`。
-   `U4`：產生 `state_ref` 與 `frequency`。
-   `U6`：依照 `duty` 產生 PWM 輸出 `led_go`。
-   `U7`：依照 `frequency` 與 `light_clk` 更新 `duty`。

## 4. Module：`button`（按鍵消彈跳與單次觸發）

### 4.1 模組功能

`button` 模組用來處理實體按鍵輸入。它利用 24-bit
計數器，要求按鍵持續維持高電位一段時間後，才將內部訊號 `sig` 設為
1。接著透過延遲訊號 `sig_dly` 偵測 `sig` 的上升緣，輸出一個時脈週期的
`click` 脈波。

### 4.2 消彈跳計數器

``` verilog
reg [23:0] decnt;
```

當 `btn` 為高電位時，計數器逐次增加：

``` verilog
if (decnt < 24'hFFFFFF) begin
    decnt <= decnt + 24'd1;
    sig <= 1'b0;
end
else begin
    decnt <= decnt;
    sig <= 1'b1;
end
```

當計數器達到最大值 `24'hFFFFFF` 後，`sig` 變成 1。若 `btn`
回到低電位，計數器及 `sig` 都會清零。

假設系統時脈為 100 MHz，計數器從 0 計數至 `24'hFFFFFF`，所需時間約為：

\[
T=`\frac{2^{24}}{100\times10^6}`{=tex}`\approx0.16777`{=tex}`\text{ s}`{=tex}
\]

也就是按鍵需要持續按住約 167.8
ms，才會被視為有效按下。實際時間會受系統時脈頻率影響。

### 4.3 單次觸發訊號

``` verilog
sig_dly <= sig;
assign click = sig & ~sig_dly;
```

`sig_dly` 保存前一個時脈週期的 `sig`。當 `sig` 從 0 變成 1 時，`sig` 為
1 而 `sig_dly` 仍為 0，因此 `click` 只會維持一個 `clk` 週期。

這樣可以避免按鍵長時間維持高電位時，每個時脈週期都重複觸發狀態切換。

## 5. Module：`frequency_state`（頻率狀態控制）

### 5.1 模組功能

此模組接收 `change_set`，每次收到單次觸發脈波時，便更新
`state_ref`。`state_ref` 共有六個有效狀態，並依照狀態輸出不同的
`frequency` 數值。

### 5.2 狀態切換

``` verilog
if (change_set) begin
    state_ref <= state_ref + 1;
    if (state_ref >= 4'd5)
        state_ref <= 4'd0;
end
```

狀態循環如下：

``` text
0 -> 1 -> 2 -> 3 -> 4 -> 5 -> 0 -> ...
```

### 5.3 frequency 對照表

    `state_ref`   `frequency`
  ------------- -------------
              0             1
              1             2
              2             4
              3             8
              4            16
              5            32

`frequency` 是 8-bit 數值，會傳送至 `duty_countrol`，作為每次亮度更新時
duty 增加或減少的步階。

例如 `frequency=1` 時，每次 `light_clk` 有效上升緣，duty 以 1
為單位變化；`frequency=32` 時，每次則以 32
為單位變化。因此，這個訊號直接控制亮度每一步變化的幅度，而不是單獨決定
PWM 載波頻率。

## 6. Module：`light_fast`（亮度更新時脈選擇）

### 6.1 模組功能

`light_fast` 使用 28-bit 計數器 `countclk`，並根據 `state_ref` 與
`state_fast` 選擇計數器中的一個 bit，作為
`light_clk`。此外，`change_fast_set` 會使 `state_fast` 在 0 至 5
之間循環。

### 6.2 `state_fast` 狀態切換

``` verilog
if (change_fast_set) begin
    state_fast <= state_fast + 1;
    if (state_fast >= 4'd5)
        state_fast <= 4'd0;
end
```

狀態循環為：

``` text
0 -> 1 -> 2 -> 3 -> 4 -> 5 -> 0 -> ...
```

### 6.3 `countclk` 計數器與位元選擇

``` verilog
reg [27:0] countclk;
parameter base = 5'd14;
```

計數器在每個 `clk` 上升緣加一：

``` verilog
countclk <= countclk + 28'd1;
```

程式依照 `state_ref` 選擇不同的計數器位元：

    `state_ref` `light_clk` 選取位元
  ------------- -----------------------------
              0 `countclk[14 + state_fast]`
              1 `countclk[15 + state_fast]`
              2 `countclk[16 + state_fast]`
              3 `countclk[17 + state_fast]`
              4 `countclk[18 + state_fast]`
              5 `countclk[19 + state_fast]`

因此，實際選取的位元索引可寫成：

\[ index=14+state_ref+state_fast \]

兩個狀態皆為 0 至 5，所以索引範圍為 14 至 24，沒有超出 `countclk[27:0]`
的範圍。

對於二進位計數器，第 n 位元的方波頻率為：

\[ f_n=`\frac{f_{clk}}{2^{n+1}}`{=tex} \]

若 `clk` 為 100 MHz，選取位元 14 至 24 時，`light_clk` 的頻率約從
3051.76 Hz 降至 5.96 Hz。位元索引越大，頻率越低。

因此，雖然訊號名稱為 `state_fast`，但依照目前索引公式，`state_fast`
增加會使選取的計數器位元增加，讓 `light_clk` 變慢，而不是變快。

### 6.4 `light_clk` 的產生方式

原始程式在 `always @(posedge clk or posedge rst)` 區塊中，以 blocking
assignment `=` 更新
`light_clk`。因此它是由系統時脈觸發的暫存輸出，並非直接的組合式計數器位元輸出。這個實作細節會影響
`light_clk` 的相位與更新時機，且 `light_clk` 又被用作 `duty_countrol`
的時脈，實作時應特別檢查衍生時脈的時序與波形。

## 7. Module：`duty_countrol`（Duty Cycle 亮度控制）

### 7.1 模組功能

此模組使用 `light_clk` 作為時脈，控制 8-bit `duty` 在 255 與 0
之間來回變化，形成先變暗再變亮的循環。

模組使用一個 1-bit 狀態暫存器 `state`：

  狀態        參數   功能
  ----------- ------ ---------------
  `darker`    0      逐步降低 duty
  `lighter`   1      逐步增加 duty

### 7.2 重置狀態

``` verilog
duty <= 8'd255;
state <= darker;
```

重置時，duty 設為 255，狀態設為 `darker`。PWM
輸出因此會從接近最大占空比開始，接著逐步降低亮度。

### 7.3 變暗流程

``` verilog
if (duty >= frequency)
    duty <= duty - frequency;
else begin
    duty <= 8'd0;
    state <= lighter;
end
```

在 `darker` 狀態下，每次 `light_clk` 上升緣都會將 duty 減去
`frequency`。若剩餘 duty 小於一次減少的步階，則直接設定為 0，並切換至
`lighter`。

### 7.4 變亮流程

``` verilog
if (duty <= 8'd255-frequency)
    duty <= duty + frequency;
else begin
    state <= darker;
    duty <= 8'd255;
end
```

在 `lighter` 狀態下，每次 `light_clk` 上升緣都會將 duty 增加
`frequency`。若再增加一次會超過 255，則直接設定為 255，並切回 `darker`。

### 7.5 Duty 變化示例

例如 `frequency=32`，理想的變化序列為：

``` text
255 -> 223 -> 191 -> 159 -> 127 -> 95 -> 63 -> 31 -> 0
 0  ->  32 ->  64 ->  96 -> 128 -> 160 -> 192 -> 224 -> 255
```

由於 255 無法被 32 整除，下降與上升的最後一步會直接設定為 0 或
255，以確保 duty 不會超出範圍。

`frequency` 越大，每次 duty 改變的幅度越大；在相同 `light_clk`
頻率下，完整亮暗循環所需的更新次數越少。

## 8. Module：`pwm`（PWM 訊號產生）

### 8.1 模組功能

`pwm` 使用系統時脈 `clk` 產生 8-bit 計數器，並將計數器與 `duty`
比較，輸出 PWM 波形 `pwm_out`。此訊號連接至頂層輸出 `led_go`。

### 8.2 PWM 計數器

``` verilog
reg [7:0] counter;
```

計數器從 0 增加至 255，之後回到 0：

``` verilog
if (counter >= 8'd255)
    counter <= 8'd0;
else
    counter <= counter + 1;
```

因此每 256 個系統時脈完成一個 PWM 週期。

### 8.3 Duty 比較

``` verilog
if (counter < duty)
    pwm_out <= 1'b1;
else
    pwm_out <= 1'b0;
```

當計數器小於 duty 時，PWM 輸出為高電位；否則輸出低電位。

理想占空比可表示為：

\[ Duty Ratio`\approx`{=tex}`\frac{duty}{256}`{=tex} \]

PWM 頻率為：

\[ f\_{PWM}=`\frac{f_{clk}}{256}`{=tex} \]

若系統時脈為 100 MHz：

\[ f\_{PWM}=`\frac{100MHz}{256}`{=tex}=390.625kHz \]

### 8.4 Duty 與 LED 亮度

    duty   理想占空比 LED 亮度趨勢
  ------ ------------ --------------
       0           0% 最暗／熄滅
      64          25% 較暗
     128          50% 中等
     192          75% 較亮
     255    約 99.61% 接近最亮

由於比較條件為 `counter < duty`，當 duty=255 時，計數器 0 至 254
輸出高電位，計數器 255 輸出低電位，因此不是完全 100% 高電位。

## 9. Module：`division`

### 9.1 模組功能

`division` 使用 28-bit 計數器，將 `cnt[1]` 指派給 `vga_clk`：

``` verilog
assign vga_clk = cnt[1];
```

若輸入 `clk` 為 100 MHz，`vga_clk` 為 25 MHz。

不過，頂層目前沒有啟用 VGA 模組，且 `vga_clk`
沒有連接至其他啟用中的模組。因此此分頻模組目前不影響 LED PWM
亮度控制的主要訊號路徑。

## 10. 系統操作與參數關係

### 10.1 按鍵功能

  ---------------------------------------------------------------------------
  按鍵              消彈跳輸出          控制模組            作用
  ----------------- ------------------- ------------------- -----------------
  `change`          `change_set`        `frequency_state`   切換 `frequency`
                                                            步階

  `change_fast`     `change_fast_set`   `light_fast`        切換 `light_clk`
                                                            選取位元
  ---------------------------------------------------------------------------

### 10.2 兩組狀態的影響

  ------------------------------------------------------------------------------------
  控制狀態                影響的參數              依照目前 RTL 的效果
  ----------------------- ----------------------- ------------------------------------
  `state_ref`             `frequency` 及          改變 duty
                          `light_clk` 索引        每次變化的步階，也改變更新時脈頻率

  `state_fast`            `light_clk` 索引        增加索引，使 `light_clk` 頻率降低
  ------------------------------------------------------------------------------------

因此，`change` 並不是只改變一個參數：它同時影響 `frequency` 及
`light_clk` 選取位元。`change_fast` 則只改變
`state_fast`，透過改變選取位元來調整 duty 更新速度。

## 11. 設計檢查與注意事項

### 11.1 `light_clk` 是衍生時脈

`light_clk` 是由 `countclk` 的動態位元選擇產生，並被用作 `duty_countrol`
的時脈。FPGA 設計中，使用一般邏輯產生的訊號作為另一個模組的
clock，可能增加時脈路由與時序約束的複雜度。

較常見的改善方向是讓 `duty_countrol` 仍使用主時脈
`clk`，再由計數器產生單週期 clock-enable pulse，於 enable 有效時更新
duty。如此可避免把一般邏輯訊號當作新時脈。

### 11.2 `light_fast` 中的 blocking assignment

原始程式在時脈觸發的程序區塊中使用：

``` verilog
light_clk = countclk[...];
```

對於時序邏輯，通常建議使用 nonblocking assignment
`<=`。不過，若直接更改，仍應一併檢查 `light_clk` 的相位、觸發邊緣與下游
`duty_countrol` 的行為，不能只替換符號便假設時序完全相同。

### 11.3 `state_ref` 同時控制兩種效果

`state_ref` 同時決定 `frequency` 與 `light_clk` 的索引。這表示切換
`change` 時，亮度每一步的 duty
變化量與更新頻率都會改變。若原始設計希望兩者獨立調整，則應重新檢視這個連接方式。

### 11.4 `state_fast` 名稱與實際速度方向

目前選取位元為：

\[ index=14+state_ref+state_fast \]

計數器位元索引越大，頻率越低。因此 `state_fast` 數值增加時，`light_clk`
會變慢。若預期按下 `change_fast`
後讓呼吸效果加快，則目前索引遞增方向與預期相反。

### 11.5 PWM 的最大 duty

由於 PWM 比較條件是 `counter < duty`，duty 最大值 255
時仍會有一個計數狀態輸出低電位，最大占空比約為 99.61%。若需要真正 100%
輸出，需另外設計 duty=255 的特例。

### 11.6 按鍵計數時間

`button` 的計數器需要累積到 24'hFFFFFF。若系統時脈為 100
MHz，按鍵判定時間約 167.8
ms。這個時間比常見的數毫秒消彈跳時間長，可能讓使用者感覺按鍵反應較慢。是否調整應依實際按鍵與操作需求決定。

### 11.7 VGA 模組目前未啟用

頂層的 `vga` 實例整段被註解，且 VGA
相關輸出埠也被註解。因此目前實際啟用的設計是 LED PWM
亮度控制，並沒有輸出 VGA 畫面。

## 12. 模組功能總表

  ---------------------------------------------------------------------------------------------------------------------
  Module              主要功能               主要輸入                                       主要輸出
  ------------------- ---------------------- ---------------------------------------------- ---------------------------
  `top_pwmgo`         整合 LED PWM 控制系統  `clk`、`rst`、兩個按鍵                         `led_go`

  `button`            按鍵消彈跳與單次觸發   `clk`、`rst`、`btn`                            `click`

  `frequency_state`   切換亮度步階設定       `clk`、`rst`、`change_set`                     `state_ref`、`frequency`

  `light_fast`        選擇 duty 更新時脈     `clk`、`rst`、`change_fast_set`、`state_ref`   `state_fast`、`light_clk`

  `duty_countrol`     產生往返變化的 duty    `rst`、`light_clk`、`frequency`                `duty`

  `pwm`               產生 PWM 波形          `clk`、`rst`、`duty`                           `pwm_out`

  `division`          產生 VGA 分頻時脈      `clk`、`rst`                                   `vga_clk`
  ---------------------------------------------------------------------------------------------------------------------

## 13. 結論

本設計利用 PWM 技術控制 LED 的平均輸出功率，並透過 duty cycle
的週期性變化，達到 LED
由亮轉暗、再由暗轉亮的呼吸燈效果。`frequency_state` 控制 duty
每次增加或減少的步階，`light_fast` 則利用計數器不同位元選擇 duty
更新時脈；`duty_countrol` 負責產生 0 至 255 之間往返變化的 duty，最後由
`pwm` 轉換為實際輸出至 LED 的 PWM 訊號。

兩個按鍵分別提供亮度步階及更新速度的切換功能。整體設計將按鍵輸入、亮度控制與
PWM 波形產生分成不同模組，便於個別驗證與後續修改。實際 FPGA
實作時，需特別留意衍生時脈、按鍵反應時間、PWM 最大占空比，以及
`state_fast` 增加時實際更新頻率下降的特性。
