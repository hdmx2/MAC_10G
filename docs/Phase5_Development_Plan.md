
# MAC_10G Phase 5 寮€鍙戣鍒?
> 鐗堟湰锛歏1.0 | 缂栧埗鏃ユ湡锛?026-08-11 | 缂栧埗浜猴細SA | 鐘舵€侊細寰呰瘎瀹?>
> 渚濇嵁鏂囨。锛欴evelopment_Plan.md V1.1, Phase4_Development_Plan.md, Detailed_Design.md, Review_Report_Phase4.md, Issue_Log.md, Lessons_Learned.md

---

## 1. Phase 5 鑼冨洿涓庤竟鐣?
### 1.1 鑼冨洿鐣屽畾

Phase 5 鍦ㄥ師寮€鍙戣鍒掍腑瀹氫箟涓?鍙潬鎬у畨鍏ㄥ姛鑳斤紙Week 15-16锛?锛屼絾鍩轰簬 Phase 4 璇勫缁撹鍙婂疄闄呬氦浠樼姸鎬侊紝Phase 5 鎵╁睍涓轰互涓嬩簲涓粍鎴愰儴鍒嗭細

| 缁勬垚閮ㄥ垎 | 鏉ユ簮 | 璇存槑 |
|----------|------|------|
| **Part A: PCS 鏈畬鎴愭ā鍧?* | DD trace matrix | 5 涓?DD 宸插畾涔変絾鏈疄鐜扮殑 PCS/PHY 妯″潡 |
| **Part B: 鍙潬鎬у畨鍏ㄥ姛鑳?* | 寮€鍙戣鍒?Phase 5 鍘熷畾涔?| WDT 蹇冭烦鐩戞祴鍣ㄣ€佽繃娓╀繚鎶ゃ€佹椂閽熶涪澶辨娴?|
| **Part C: 椤跺眰闆嗘垚涓庣患鍚?* | Phase 4 璇勫寤鸿 | mac_10g_top 鍏ㄩ泦鎴?wrapper銆乂ivado 缁煎悎銆佹椂搴忔敹鏁涖€丆DC 鎶ュ憡 |
| **Part D: 閬楃暀椤瑰叧闂?* | Issue_Log + Review_Report | MIN-DEC-02銆佽鐩栫巼琛ュ厖銆丩int 妫€鏌ャ€丱pen Issues 鏀跺壊 |
| **Part E: 鏂囨。瀹屽杽** | 寮€鍙戣鍒?Phase 7 鍓嶇Щ | 鐢ㄦ埛鎵嬪唽銆侀泦鎴愭墜鍐屻€丮TBF 鎶ュ憡 |

### 1.2 杈撳叆

| 杈撳叆椤?| 璺緞 | 鐢ㄩ€?|
|--------|------|------|
| 寮€鍙戣鍒?V1.1 | `docs/Development_Plan.md` | Phase 5 鍘熷畾涔夛紙鍙潬鎬э級銆乄BS 缂栧彿浣撶郴銆乀DD 娴佺▼ |
| Phase 4 寮€鍙戣鍒?| `docs/Phase4_Development_Plan.md` | WBS 缂栧彿浣撶郴寤剁画 |
| 璇︾粏璁捐 | `docs/Detailed_Design.md` | Part A 5 妯″潡鎺ュ彛/FSM/鍙傛暟瀹氫箟 |
| Phase 4 瀹℃煡鎶ュ憡 | `docs/Review_Report_Phase4.md` | 6 Minor 寤鸿銆? Open 椋庨櫓銆佽鐩栫巼/缁煎悎/CDC 寤鸿 |
| Issue Log | `docs/Issue_Log.md` | 25 Open Issues 闇€璇勪及鏀跺壊 |
| 缁忛獙鏁欒搴?| `docs/Lessons_Learned.md` | LL-016~030 缂撹В渚濇嵁 |
| 宸插畬鎴?RTL (34 .sv) | `rtl/*/*.sv` | 鎺ュ彛淇″彿鎻愬彇銆佹ā鍧椾緥鍖栧弬鑰?|
| mac_10g_top 楠ㄦ灦 | `rtl/top/mac_10g_top.sv` (9.3KB) | 椤跺眰闆嗘垚璧风偣 |

### 1.3 杈撳嚭

| 杈撳嚭椤?| 璺緞 | 璇存槑 |
|--------|------|------|
| pcs_gearbox RTL + TB + SVA | `rtl/pcs/pcs_gearbox.sv` | WBS-5-A.1 |
| pcs_ber_monitor RTL + TB + SVA | `rtl/pcs/pcs_ber_monitor.sv` | WBS-5-A.2 |
| pcs_rx_elastic_buffer RTL + TB + SVA | `rtl/pcs/pcs_rx_elastic_buffer.sv` | WBS-5-A.3 |
| pcs_pma_wrapper RTL + TB + SVA | `rtl/pcs/pcs_pma_wrapper.sv` | WBS-5-B.1 |
| phy_adapt_10g RTL + TB + SVA | `rtl/pcs/phy_adapt_10g.sv` | WBS-5-B.2 |
| 鍙潬鎬фā鍧?脳 3 | `rtl/mgmt/wdt_hb_monitor.sv` / `thermal_protect.sv` / `clock_monitor.sv` | WBS-5-C.1~3 |
| mac_10g_top 瀹屾暣 wrapper | `rtl/top/mac_10g_top.sv` | WBS-5-D.1 |
| Vivado 缁煎悎 Tcl + 绾︽潫 | `synth/run_vivado.tcl`, `constraints/*.xdc` | WBS-5-D.2 |
| CDC 鎶ュ憡 | `docs/CDC_Report_Phase5.md` | WBS-5-D.3 |
| 瑕嗙洊鐜囨姤鍛?| `docs/Coverage_Report_Phase5.md` | WBS-5-D.4 |
| 鐢ㄦ埛鎵嬪唽 | `docs/User_Manual.md` | WBS-5-E.1 |
| 闆嗘垚鎵嬪唽 | `docs/Integration_Guide.md` | WBS-5-E.2 |
| Phase 5 瀹℃煡鎶ュ憡 | `docs/Phase5_Review_Report.md` | 闃舵鏈?|
| 鏂囨。鍚屾鏇存柊 | `docs/Detailed_Design.md` / `docs/Issue_Log.md` | 鎸佺画 |

---

## 2. WBS 瀹屾暣鍒嗚В

### 2.1 WBS 缁撴瀯涓庣紪鍙蜂綋绯?
```
Phase 5: PCS 鏀跺熬 + 鍙潬鎬?+ 闆嗘垚缁煎悎 + 鏂囨。 (璁″垝 6 鍛? 30 宸ヤ綔鏃?
鈹溾攢鈹€ Part A: PCS 鏈畬鎴愭ā鍧?(Week 1-2)
鈹?  鈹溾攢鈹€ 5-A.1  WBS-5.1 pcs_gearbox (66-bit鈫?2-bit 鍙屽悜浣嶅杞崲)
鈹?  鈹溾攢鈹€ 5-A.2  WBS-5.2 pcs_ber_monitor (婊戝姩绐楀彛 BER 鐩戞祴)
鈹?  鈹斺攢鈹€ 5-A.3  WBS-5.3 pcs_rx_elastic_buffer (卤100ppm 鏃堕挓琛ュ伩)
鈹溾攢鈹€ Part B: PCS/PMA 闆嗘垚 + PHY 閫傞厤 (Week 2-3)
鈹?  鈹溾攢鈹€ 5-B.1  WBS-5.4 pcs_pma_wrapper (PCS 10 妯″潡闆嗘垚 + GTY 瀵规帴)
鈹?  鈹斺攢鈹€ 5-B.2  WBS-5.5 phy_adapt_10g (XGMII 32-bit DDR 鈫?GMII 64-bit 杞崲)
鈹溾攢鈹€ Part C: 鍙潬鎬у畨鍏ㄥ姛鑳?(Week 3-4)
鈹?  鈹溾攢鈹€ 5-C.1  WBS-5.6 wdt_hb_monitor (WDT 蹇冭烦鐩戞祴 + 娲诲姩瓒呮椂)
鈹?  鈹溾攢鈹€ 5-C.2  WBS-5.7 thermal_protect (涓夌骇杩囨俯淇濇姢 + 杩熸粸)
鈹?  鈹斺攢鈹€ 5-C.3  WBS-5.8 clock_monitor (鏃堕挓涓㈠け妫€娴?+ failsafe)
鈹溾攢鈹€ Part D: 椤跺眰闆嗘垚涓庣患鍚?(Week 4-6)
鈹?  鈹溾攢鈹€ 5-D.1  WBS-5.9 mac_10g_top 瀹屾暣闆嗘垚 (PCS+PMA+MAC+MGMT+RELIABILITY)
鈹?  鈹溾攢鈹€ 5-D.2  WBS-5.10 Vivado 缁煎悎 + 鏃跺簭鏀舵暃
鈹?  鈹溾攢鈹€ 5-D.3  WBS-5.11 CDC 楠岃瘉涓庣害鏉?鈹?  鈹斺攢鈹€ 5-D.4  WBS-5.12 浠ｇ爜瑕嗙洊鐜囬噺鍖栭獙璇?鈹斺攢鈹€ Part E: 鏂囨。涓庨仐鐣欓」 (Week 5-6)
    鈹溾攢鈹€ 5-E.1  WBS-5.13 鐢ㄦ埛鎵嬪唽
    鈹溾攢鈹€ 5-E.2  WBS-5.14 闆嗘垚鎵嬪唽
    鈹斺攢鈹€ 5-E.3  WBS-5.15 閬楃暀 Issue 鏀跺壊 + MIN-DEC-02 澶勭疆
```

### 2.2 鎬诲伐鏈?
| 椤圭洰 | 鍐呭 |
|------|------|
| **鎬诲伐鏈?* | 6 鍛?/ 30 宸ヤ綔鏃?|
| **TDD 妯″潡鏁?* | 12 涓柊妯″潡锛堝惈 5 PCS + 3 鍙潬鎬?+ 2 闆嗘垚 + 1 椤跺眰 + 1 缁煎悎锛?|
| **棰勬湡 Commit** | 36+ (12 妯″潡 脳 3 TDD 闃舵) + 鏂囨。/淇 |
| **棰勬湡 TC** | 150+ (鏂版ā鍧?~120 + 鍏ㄩ摼璺洖褰?~30) |
| **棰勬湡 SVA** | 80+ 鏉?|

---

## 3. Part A: PCS 鏈畬鎴愭ā鍧楄缁?WBS

### 3.1 WBS-5.1 pcs_gearbox (WBS-5-A.1)

| 灞炴€?| 鍐呭 |
|------|------|
| **WBS 缂栧彿** | 5-A.1 |
| **妯″潡鍚嶇О** | `pcs_gearbox` |
| **鍔熻兘鎻忚堪** | PCS 鍐呴儴 66-bit 鏁版嵁涓?GTY SerDes 32-bit 鎺ュ彛涔嬮棿鐨勫弻鍚戜綅瀹借浆鎹€俆X: 66-bit鈫?2-bit 脳 2 鎷兼帴锛汻X: 32-bit 脳 2鈫?6-bit 鎻愬彇锛屽惈 66 鍊欓€夊亸绉荤殑鍧楄竟鐣屾仮澶?|
| **璁捐渚濇嵁** | DD 搂5锛堟帴鍙ｄ俊鍙疯〃銆丟earbox ratio 66:32=33:16銆乀X/RX 鏃跺簭娉㈠舰鍥俱€丒LASTIC_BUFFER_DEPTH 鍙傛暟锛?|
| **鍙傝€冨疄鐜?* | pcs_pma_wrapper 鍐呴儴 gearbox 鏃跺簭绾︽潫锛堟潵鑷?GTY 瀵规帴锛?|
| **鍏抽敭鎸戞垬** | 66:32 闈炴暣鏁版瘮锛?3:16锛夛紝闇€璺?PCS 鏃堕挓鍩熺鐞嗗潡瀵归綈锛汻X 渚?66 鍊欓€夊亸绉昏嚜鍔ㄦ娴?|
| **TDD 娴佺▼** | RED鈫扜REEN鈫扲EFACTOR锛屼笁娈电嫭绔?commit |
| **鎺ュ彛** | TX: `tx_block_i[65:0]/tx_valid_i` 鈫?`tx_data_o[31:0]/tx_valid_o`; RX: `rx_data_i[31:0]/rx_valid_i` 鈫?`rx_block_o[65:0]/rx_valid_o`; 鎺у埗: `block_lock_i/pcs_rst_i` |
| **SVA 闇€姹?* | (1) TX gearbox ratio 33:16 浣嶅瀹堟亽; (2) RX block_lock=0 鏃?66 鍊欓€夊亸绉诲叏瑕嗙洊; (3) block_lock=1 鏃惰緭鍑哄潡瀵归綈閿佸畾 |
| **杈撳叆** | DD 搂5, `pcs_64b66b_enc.sv`/`pcs_64b66b_dec.sv` 鎺ュ彛 |
| **杈撳嚭** | `rtl/pcs/pcs_gearbox.sv`, `tb/pcs_gearbox_tb/` |
| **渚濊禆** | 鏃?|
| **浼拌宸ユ椂** | 4 澶?|
| **楠屾敹鏍囧噯** | RED/GREEN/REFACTOR 涓夋鐙珛 commit; XSim 鍥炲綊 PASS (鈮?2 TC); SVA 鍏ㄩ€氳繃; TX鈫扲X 寰€杩旀暟鎹竴鑷存€?|
| **璐ｄ换浜?* | Dev |

### 3.2 WBS-5.2 pcs_ber_monitor (WBS-5-A.2)

| 灞炴€?| 鍐呭 |
|------|------|
| **WBS 缂栧彿** | 5-A.2 |
| **妯″潡鍚嶇О** | `pcs_ber_monitor` |
| **鍔熻兘鎻忚堪** | 鍩轰簬婊戝姩绐楀彛绠楁硶鐩戞祴鎺ユ敹閾捐矾璇爜鐜囷紙BER锛夈€傜粺璁＄獥鍙ｅ唴鏃犳晥鍚屾澶达紙sh_err_o 鑴夊啿锛夋暟閲忥紝涓庡彲閰嶇疆闃堝€兼瘮杈冧骇鐢?hi_ber 鍛婅 |
| **璁捐渚濇嵁** | DD 搂7锛坰h_err_i/bip_err_i 杈撳叆銆丅ER_WINDOW_SIZE/BER_HI_THRESHOLD 鍙傛暟銆乭i_ber_o 杈撳嚭鏃跺簭锛?|
| **婊戝姩绐楀彛鏈哄埗** | 鍙厤缃獥鍙ｅぇ灏忥紙榛樿 2^16 鍛ㄦ湡锛夛紝绐楀彛鍐?sh_err 璁℃暟 > 闃堝€?鈫?hi_ber_o=1锛涚獥鍙ｆ粦鍔ㄦ椂鑷姩澶嶄綅璁℃暟鍣?|
| **TDD 娴佺▼** | RED鈫扜REEN鈫扲EFACTOR锛屼笁娈电嫭绔?commit |
| **鎺ュ彛** | `clk/rst_n/sh_err_i/bip_err_i/ber_mon_en_i` 鈫?`hi_ber_o/sh_err_cnt_o[15:0]/ber_window_o[15:0]` |
| **鍙傛暟** | `BER_WINDOW_SIZE=16'd65535`, `BER_HI_THRESHOLD=16'd16` |
| **SVA 闇€姹?* | (1) hi_ber_o 浠呭湪 ber_mon_en_i=1 鏃舵湁鏁? (2) 绐楀彛鍒版湡鍚庤鏁板櫒鑷姩澶嶄綅; (3) hi_ber 闃堝€间氦鍙夐獙璇?|
| **杈撳叆** | DD 搂7, `pcs_64b66b_dec.sv` sh_err_o 鎺ュ彛 |
| **杈撳嚭** | `rtl/pcs/pcs_ber_monitor.sv`, `tb/pcs_ber_monitor_tb/` |
| **渚濊禆** | 鏃狅紙鐙珛浜庡叾浠?PCS 妯″潡锛?|
| **浼拌宸ユ椂** | 2 澶?|
| **楠屾敹鏍囧噯** | RED/GREEN/REFACTOR 涓夋 commit; XSim 鍥炲綊 PASS (鈮? TC); 婊戝姩绐楀彛 + 闃堝€间氦鍙?+ 鍛婅淇濇寔楠岃瘉 |
| **璐ｄ换浜?* | Dev |

### 3.3 WBS-5.3 pcs_rx_elastic_buffer (WBS-5-A.3)

| 灞炴€?| 鍐呭 |
|------|------|
| **WBS 缂栧彿** | 5-A.3 |
| **妯″潡鍚嶇О** | `pcs_rx_elastic_buffer` |
| **鍔熻兘鎻忚堪** | RX 璺緞寮规€х紦鍐诧紝琛ュ伩 XGMII 鏃堕挓鍩燂紙156.25MHz锛変笌 PCS 鎭㈠鏃堕挓鍩燂紙~322.265625MHz 卤100ppm锛夌殑棰戠巼鍋忓樊銆傞€氳繃 FIFO + 姘翠綅绠＄悊瀹炵幇鏃堕挓鍩熼殧绂?|
| **璁捐渚濇嵁** | DD 搂8锛團IFO 娣卞害 = ELASTIC_BUFFER_DEPTH銆乤full/empty 姘翠綅绠＄悊銆両DLE 鎻掑叆/鍒犻櫎绛栫暐銆乀X 渚?pcs_pma_wrapper 鍐呭祵 TX buffer锛?|
| **鍏抽敭鏈哄埗** | afull 鏃舵彃鍏?IDLE 鎺у埗瀛楋紙/I/锛夛紝empty 鏃跺垹闄?IDLE锛汭PG 鏈熼棿鎿嶄綔閬垮厤褰卞搷甯у唴瀹癸紙鍙傝€?Clause 49.2.7锛?|
| **TDD 娴佺▼** | RED鈫扜REEN鈫扲EFACTOR锛屼笁娈电嫭绔?commit |
| **鎺ュ彛** | 鍐欎晶: `wr_clk/wr_data_i[65:0]/wr_en_i`; 璇讳晶: `rd_clk/rd_data_o[65:0]/rd_en_o`; 鐘舵€? `afull_o/empty_o/overflow_o` |
| **鍙傛暟** | `ELASTIC_BUFFER_DEPTH=512`, `AFULL_THRESH=480`, `EMPTY_THRESH=32` |
| **SVA 闇€姹?* | (1) afull鈫扞DLE 鎻掑叆; (2) empty鈫扞DLE 鍒犻櫎; (3) overflow 涓嶄細闈欓粯涓㈡暟鎹? (4) 璺ㄦ椂閽熷煙瀹夊叏锛堝啓鎸囬拡/璇绘寚閽?CDC锛?|
| **杈撳叆** | DD 搂8, `pcs_gearbox` rx_data 鎺ュ彛 |
| **杈撳嚭** | `rtl/pcs/pcs_rx_elastic_buffer.sv`, `tb/pcs_rx_elastic_buffer_tb/` |
| **渚濊禆** | WBS-5.1 gearbox (鎺ュ彛瀹氫箟) |
| **浼拌宸ユ椂** | 3 澶?|
| **楠屾敹鏍囧噯** | 涓夋 commit; XSim PASS (鈮?0 TC, 鍚?卤200ppm 棰戠巼鍋忓樊); CDC 瀹夊叏楠岃瘉; IDLE 鎿嶄綔涓嶅奖鍝嶅抚鏁版嵁 |
| **璐ｄ换浜?* | Dev |

---

## 4. Part B: PCS/PMA 闆嗘垚璇︾粏 WBS

### 4.1 WBS-5.4 pcs_pma_wrapper (WBS-5-B.1)

| 灞炴€?| 鍐呭 |
|------|------|
| **WBS 缂栧彿** | 5-B.1 |
| **妯″潡鍚嶇О** | `pcs_pma_wrapper` |
| **鍔熻兘鎻忚堪** | PCS 瀛愮郴缁熼《灞傚皝瑁咃紝渚嬪寲鍏ㄩ儴 10 涓?PCS 妯″潡锛坋nc/dec/scrambler/descrambler/gearbox/block_sync/ber_monitor/elastic_buffer/pma_reset/pma_loopback_mux锛夛紝鎻愪緵缁熶竴鐨?PCS鈫扨MA 鎺ュ彛锛圱X_CLK/RX_CLK 瀵归綈鍒?pma_gtys_wrapper锛?|
| **璁捐渚濇嵁** | DD 搂9锛圥CS 鍐呴儴鏁版嵁娴佸浘銆?2妯″潡渚嬪寲灞傛銆乸ma_reset_controller 鎺ュ叆銆乸cs_ready 淇″彿鏍戙€乀X/RX 寮规€х紦鍐插唴宓屻€丳RBS 娴嬭瘯鎺ュ彛锛?|
| **渚嬪寲灞傛** | (1) pcs_64b66b_enc 鈫?pcs_scrambler 鈫?TX gearbox 鈫?pma_loopback_mux 鈫?pma_gtys_wrapper; (2) pma_gtys_wrapper 鈫?pma_loopback_mux 鈫?RX gearbox 鈫?pcs_block_sync 鈫?pcs_descrambler 鈫?pcs_64b66b_dec 鈫?elastic_buffer |
| **鍏抽敭鎸戞垬** | 12 妯″潡淇″彿瀵归綈锛坈lk/rst_n 缁熶竴銆乿alid 鎻℃墜閾惧畬鏁存€с€佺幆鍥炶矾寰?MUX 鎻掑叆鐐圭‘淇濇暟鎹矾寰勪笉鎴柇锛?|
| **TDD 娴佺▼** | RED: stub + 鎺ュ彛 TB锛堣嚦灏戦獙璇?12 妯″潡渚嬪寲鏃犵鍙ｄ笉鍖归厤锛? GREEN: 瀹屾暣浜掕仈 鈫?鏁版嵁娴佺幆鍥?TB; REFACTOR: SVA+cover |
| **鎺ュ彛** | 鐢ㄦ埛渚? `xgmii_txd_i[63:0]/txc_i[7:0]/valid_i` 鈫?`xgmii_rxd_o[63:0]/rxc_o[7:0]/valid_o`; PMA 渚? GTY 32-bit TX/RX + 鎺у埗淇″彿; 鐜洖: mode_i[1:0]; 鐘舵€? block_lock_o/hi_ber_o/pcs_ready_o |
| **SVA 闇€姹?* | (1) 鍏ㄨ矾寰勬暟鎹竴鑷存€э紙enc鈫抎ec 寰€杩? scrambler鈫抎escrambler 寰€杩旓級; (2) pcs_ready_o 浠呭湪鎵€鏈夊瓙妯″潡灏辩华鍚庢媺璧? (3) 鐜洖妯″紡鍒囨崲鏃犳瘺鍒?|
| **杈撳叆** | DD 搂9, 宸插畬鎴?PCS/PMA 鍏ㄩ儴 .sv 鏂囦欢鎺ュ彛 |
| **杈撳嚭** | `rtl/pcs/pcs_pma_wrapper.sv` |
| **渚濊禆** | WBS-5.1 gearbox + WBS-5.3 elastic_buffer (绔彛瀹氫箟) |
| **浼拌宸ユ椂** | 3 澶?|
| **楠屾敹鏍囧噯** | XSim 闆嗘垚鍥炲綊 PASS (鈮?6 TC); 寰€杩旀暟鎹竴鑷存€? 鐜洖 4 妯″紡鍏ㄩ獙璇? SVA 鍏ㄩ€氳繃 |
| **璐ｄ换浜?* | Dev |

### 4.2 WBS-5.5 phy_adapt_10g (WBS-5-B.2)

| 灞炴€?| 鍐呭 |
|------|------|
| **WBS 缂栧彿** | 5-B.2 |
| **妯″潡鍚嶇О** | `phy_adapt_10g` |
| **鍔熻兘鎻忚堪** | XGMII 32-bit DDR (156.25MHz) 鈫?鍐呴儴 GMII 64-bit (156.25MHz) 鎺ュ彛閫傞厤銆傚疄鐜?DDR 鍙岃竟娌挎暟鎹崟鑾蜂笌鐢熸垚锛孋DC 鍒板唴閮?GMII 鏃堕挓鍩?|
| **璁捐渚濇嵁** | DD 搂10锛圶GMII DDR 閲囨牱鏃跺簭銆亁gmii_txd/rxd 鍙岃竟娌垮瘎瀛樺櫒銆乼xc 鎺у埗浣?DDR 缂栫爜銆乆GMII鈫扜MII 杞崲鏄犲皠琛級 |
| **鏍稿績鏈哄埗** | TX: 64-bit SDR 鈫?32-bit DDR (posedge data + negedge data); RX: 32-bit DDR 鈫?64-bit SDR (IDDR 鍘熻鎴栨墜宸ュ弻杈规部鎹曡幏); txc 浣嶆墿灞?8鈫?锛堟瘡 bit 瀵瑰簲涓€涓?lane锛?|
| **TDD 娴佺▼** | RED鈫扜REEN鈫扲EFACTOR |
| **鎺ュ彛** | PHY 渚? `xgmii_txd_o[31:0]/txc_o[3:0]/xgmii_rxd_i[31:0]/rxc_i[3:0]`; MAC 渚? `gmii_txd_o[63:0]/txc_o[7:0]/gmii_rxd_i[63:0]/rxc_i[7:0]`; 鎺у埗: xgmii_clk/rst_n |
| **鍙傛暟** | `DDR_PIPE_STAGES=2` |
| **SVA 闇€姹?* | (1) DDR鈫扴DR 鏁版嵁瀹屾暣鎬? (2) txc 浣嶅鎵╁睍 4鈫? 姝ｇ‘鏄犲皠; (3) 鍙岃竟娌块噰鏍锋棤浜氱ǔ鎬侊紙鏃跺簭鍋囪锛?|
| **杈撳叆** | DD 搂10, `xgmii_if.sv` 鎺ュ彛 |
| **杈撳嚭** | `rtl/pcs/phy_adapt_10g.sv`, `tb/phy_adapt_10g_tb/` |
| **渚濊禆** | 鏃?|
| **浼拌宸ユ椂** | 2.5 澶?|
| **楠屾敹鏍囧噯** | XSim PASS (鈮? TC); DDR鈫擲DR 鏁版嵁涓€鑷存€? txc 鏄犲皠楠岃瘉 |
| **璐ｄ换浜?* | Dev |

---

## 5. Part C: 鍙潬鎬у畨鍏ㄥ姛鑳借缁?WBS

### 5.1 WBS-5.6 wdt_hb_monitor (WBS-5-C.1)

| 灞炴€?| 鍐呭 |
|------|------|
| **WBS 缂栧彿** | 5-C.1 |
| **妯″潡鍚嶇О** | `wdt_hb_monitor` |
| **鍔熻兘鎻忚堪** | WDT 蹇冭烦鐩戞祴鍣紝鐩戞帶绯荤粺蹇冭烦锛坔eartbeat锛夋槸鍚﹀湪瓒呮椂鍛ㄦ湡鍐呭埌杈撅紝闃叉娲婚攣/姝婚攣銆傚惈娲诲姩瓒呮椂妫€娴?+ 寮傚父蹇冭烦棰戠巼鍛婅 |
| **璁捐渚濇嵁** | Dev_Plan 搂5.6, DD 搂5.5 CSR 0xA40~0xA4F, Mac_1G WDT 鏋舵瀯澶嶇敤 |
| **鏍稿績鏈哄埗** | 娲诲姩瓒呮椂锛氬績璺宠秴鏃舵湭鍒?鈫?wdt_timeout_o=1; 蹇冭烦棰戠巼寮傚父锛氬績璺抽棿闅?> HB_THRESH 鈫?hb_warning_o=1; 瓒呮椂鍚庡浣嶅彲閫夛紙CSR WDT_CTRL.reset_en锛?|
| **鍙傝€冨疄鐜?* | Mac_1G `wdt_hb_monitor.sv`锛圴7 宸查獙璇侊級锛岄€傞厤 10G 鏃堕挓 |
| **TDD 娴佺▼** | RED鈫扜REEN鈫扲EFACTOR |
| **鎺ュ彛** | `clk/rst_n/heartbeat_i` 鈫?`wdt_timeout_o/hb_warning_o/hb_count_o[31:0]`; CSR: `timeout_i[31:0]/hb_thresh_i[31:0]/ctrl_i[1:0]` |
| **鍙傛暟** | `DEFAULT_TIMEOUT=125000000` (1s@125MHz), `DEFAULT_HB_THRESH=100` |
| **SVA 闇€姹?* | (1) wdt_timeout 浠呭湪鏃?heartbeat 鏃惰Е鍙? (2) hb_warning 棰戠巼妫€娴嬬簿搴? (3) timeout 鍚庝笉鑷姩鎭㈠鐩村埌 heartbeat 鍒拌揪 |
| **杈撳叆** | Dev_Plan 搂5.6, Mac_1G wdt_hb_monitor 浠ｇ爜 |
| **杈撳嚭** | `rtl/mgmt/wdt_hb_monitor.sv`, `tb/wdt_hb_monitor_tb/` |
| **渚濊禆** | 鏃?|
| **浼拌宸ユ椂** | 1.5 澶?|
| **楠屾敹鏍囧噯** | RED/GREEN/REFACTOR; XSim PASS (鈮? TC); 10G 鏃堕挓閫傞厤楠岃瘉 |
| **璐ｄ换浜?* | Dev |

### 5.2 WBS-5.7 thermal_protect (WBS-5-C.2)

| 灞炴€?| 鍐呭 |
|------|------|
| **WBS 缂栧彿** | 5-C.2 |
| **妯″潡鍚嶇О** | `thermal_protect` |
| **鍔熻兘鎻忚堪** | 涓夌骇杩囨俯淇濇姢锛歍1 鍛婅锛?5掳C锛夈€乀2 闄嶉锛堝姩鎬佹椂閽熼棬鎺э級銆乀3 鍏虫柇锛?5掳C锛夛紝鍚?10掳C 杩熸粸锛?5掳C 鎭㈠锛?|
| **璁捐渚濇嵁** | Dev_Plan 搂5.6, DD CSR 0xA50~0xA5F, Mac_1G thermal_protect 鏋舵瀯澶嶇敤 |
| **鍙傝€冨疄鐜?* | Mac_1G `thermal_protect.sv`锛圴7 涓夌骇淇濇姢宸茬ǔ瀹氾級 |
| **TDD 娴佺▼** | RED鈫扜REEN鈫扲EFACTOR |
| **鎺ュ彛** | `clk/rst_n/temp_i[15:0]` 鈫?`alarm_o/throttle_o/shutdown_o`; CSR: `thresh_high_i/thresh_low_i/thresh_crit_i/ctrl_i` |
| **鍙傛暟** | `TEMP_ALARM=850` (85.0掳C脳10), `TEMP_CRIT=950`, `TEMP_RECOVER=750`, `HYSTERESIS=100` (10.0掳C脳10) |
| **SVA 闇€姹?* | (1) 涓夌骇闃堝€间氦鍙夋纭? (2) 杩熸粸涓嶅洖寮? (3) shutdown 涓嶅彲鑷姩鎭㈠ |
| **杈撳叆** | Dev_Plan 搂5.6, Mac_1G thermal_protect |
| **杈撳嚭** | `rtl/mgmt/thermal_protect.sv`, `tb/thermal_protect_tb/` |
| **渚濊禆** | 鏃?|
| **浼拌宸ユ椂** | 1.5 澶?|
| **楠屾敹鏍囧噯** | XSim PASS (鈮? TC); 涓夌骇闃堝€?+ 杩熸粸鍏ㄨ鐩?|
| **璐ｄ换浜?* | Dev |

### 5.3 WBS-5.8 clock_monitor (WBS-5-C.3)

| 灞炴€?| 鍐呭 |
|------|------|
| **WBS 缂栧彿** | 5-C.3 |
| **妯″潡鍚嶇О** | `clock_monitor` |
| **鍔熻兘鎻忚堪** | 鏃堕挓涓㈠け妫€娴嬪櫒锛岀洃鎺у叧閿椂閽燂紙xgmii_clk/pcs_clk/s_axi_aclk锛夋槸鍚﹀仠姝㈢炕杞紝涓㈠け鏃惰Е鍙?failsafe 榛樿鍊煎垏鎹?|
| **璁捐渚濇嵁** | Dev_Plan 搂5.6, Mac_1G clock_monitor 鏋舵瀯 |
| **鏍稿績鏈哄埗** | 鍚勬椂閽熺嫭绔嬫娴嬶紙璁℃暟鍣ㄥ湪鐩爣鏃堕挓鍩熼€掑锛岀洃鎺ф椂閽熷煙瀹氭湡閲囨牱锛夛紱杩炵画 N 娆℃娴嬪埌璁℃暟鍣ㄦ湭閫掑 鈫?鏃堕挓涓㈠け鍛婅 |
| **TDD 娴佺▼** | RED鈫扜REEN鈫扲EFACTOR |
| **鎺ュ彛** | `s_axi_aclk/xgmii_clk/pcs_clk/rst_n` 鈫?`clk_lost_o[2:0]/failsafe_o` |
| **鍙傛暟** | `CLK_LOST_THRESH=100`, `MONITOR_PERIOD=1000` |
| **SVA 闇€姹?* | (1) clk_lost 浠呭湪鏃堕挓鐪熷疄鍋滄鏃惰Е鍙? (2) failsafe 鍦ㄤ换鎰忔椂閽熶涪澶辨椂鑷姩鐢熸晥; (3) 鏃堕挓鎭㈠鍚庤嚜鍔ㄨВ闄?|
| **杈撳叆** | Dev_Plan 搂5.6, Mac_1G clock_monitor |
| **杈撳嚭** | `rtl/mgmt/clock_monitor.sv`, `tb/clock_monitor_tb/` |
| **渚濊禆** | 鏃?|
| **浼拌宸ユ椂** | 2 澶?|
| **楠屾敹鏍囧噯** | XSim PASS (鈮? TC); 涓夋椂閽熺嫭绔嬫娴? failsafe 鑷姩鎭㈠ |
| **璐ｄ换浜?* | Dev |

---

## 6. Part D: 椤跺眰闆嗘垚涓庣患鍚堣缁?WBS

### 6.1 WBS-5.9 mac_10g_top 瀹屾暣闆嗘垚 (WBS-5-D.1)

| 灞炴€?| 鍐呭 |
|------|------|
| **WBS 缂栧彿** | 5-D.1 |
| **妯″潡鍚嶇О** | `mac_10g_top` (瀹屾暣椤跺眰 wrapper) |
| **鍔熻兘鎻忚堪** | 鍏?IP 椤跺眰闆嗘垚锛屼緥鍖栵細phy_adapt_10g + pcs_pma_wrapper锛堝惈鍏ㄩ儴 10 PCS/PMA 妯″潡锛? mac_10g_top(rtl/mac/) + csr_reg_map + mdio_master_45 + intr_ctrl + stats_collector + wdt_hb_monitor + thermal_protect + clock_monitor銆傜粺涓€鏃堕挓/澶嶄綅鍒嗗彂銆丄XI4-Lite CSR 鎬荤嚎妗ユ帴銆佷腑鏂仛鍚?|
| **渚嬪寲娓呭崟** | 20+ 瀛愭ā鍧楋紝5 涓椂閽熷煙锛坸gmii_clk/pcs_clk/s_axi_aclk/xgmii_ddr_clk/mdc锛?|
| **鍏抽敭鎸戞垬** | 鏃堕挓鍩熶氦鍙変俊鍙蜂竴鑷存€э紙鐗瑰埆鏄?pcs_clk 鈫?xgmii_clk 鐨?valid 鎻℃墜閾撅級锛涘浣嶆爲姝ｇ‘鎬э紙pma_reset_controller 鈫?鍏ㄥ眬 pcs_ready锛?| **TDD 娴佺▼** | RED: stub 椤跺眰 + 鎺ュ彛 TB锛堥獙璇?20+ 妯″潡渚嬪寲鏃犵鍙ｄ笉鍖归厤锛? GREEN: 瀹屾暣浜掕仈鈫掑叏閾捐矾鐜洖 TB; REFACTOR: SVA+cover |
| **鎺ュ彛** | PHY 渚? `xgmii_txp/n[0:0]` 脳 4 lanes / `xgmii_rxp/n[0:0]` 脳 4 lanes; CSR 渚? AXI4-Lite slave; 涓柇: `mac_irq_o`; 鐢ㄦ埛渚? AXI-Stream TX/RX |
| **SVA 闇€姹?* | (1) 鎵€鏈夋ā鍧椾緥鍖栫鍙ｈ繛閫氭€? (2) pcs_ready鈫掓暟鎹矾寰勬湁鏁堟椂搴? (3) 涓柇鑱氬悎 OR 閫昏緫姝ｇ‘; (4) CSR 鎬荤嚎璺ㄦā鍧楀湴鍧€鏃犲啿绐?|
| **杈撳叆** | 鍏ㄩ儴宸插畬鎴?RTL 鏂囦欢, `rtl/top/mac_10g_top.sv` 楠ㄦ灦, `rtl/mac/mac_10g_top.sv` |
| **杈撳嚭** | `rtl/top/mac_10g_top.sv` (瀹屾暣鐗? |
| **渚濊禆** | WBS-5.4 (pcs_pma_wrapper) + WBS-5.5 (phy_adapt_10g) + Part C 鍏ㄩ儴 |
| **浼拌宸ユ椂** | 4 澶?|
| **楠屾敹鏍囧噯** | 鍏ㄦā鍧椾緥鍖栨棤 Error; AXI4-Lite 鍏ㄥ湴鍧€鍙闂? 鍏ㄩ摼璺幆鍥炴暟鎹竴鑷存€? 闆嗘垚 TB 鈮?4 TC PASS |
| **璐ｄ换浜?* | Dev |

### 6.2 WBS-5.10 Vivado 缁煎悎 + 鏃跺簭鏀舵暃 (WBS-5-D.2)

| 灞炴€?| 鍐呭 |
|------|------|
| **WBS 缂栧彿** | 5-D.2 |
| **浠诲姟鎻忚堪** | Vivado 2020.2 缁煎悎/瀹炵幇/鏃跺簭鏀舵暃锛岀洰鏍囧櫒浠?xczu15eg-ffvb1156-2-i |
| **瀛愪换鍔?* | (1) 缂栧啓 `synth/run_vivado.tcl`锛堝叏娴佺▼锛歳ead_verilog鈫抯ynth_design鈫抩pt_design鈫抪lace_design鈫抮oute_design鈫抮eport_timing锛? (2) 鍒涘缓瀹屾暣绾︽潫 `constraints/mac_10g.xdc`锛堟椂閽熴€両O銆丆DC銆乫alse_path锛? (3) 淇缁煎悎 Warning/Error; (4) 鍏抽敭璺緞鏃跺簭浼樺寲锛堢洰鏍?clk=322MHz, period=3.1ns锛? (5) 璧勬簮鍒╃敤鐜囨姤鍛?|
| **绾︽潫娓呭崟** | create_clock (xgmii/pcs/s_axi)銆乻et_clock_groups -asynchronous (5 鍩?銆乻et_input_delay/set_output_delay (XGMII IO)銆丅UFG_GT + ASYNC_REG銆丆DC set_max_delay -datapath_only |
| **楠屾敹鏍囧噯** | 缁煎悎 0 Error; WNS 鈮?0ns; WHS 鈮?0ns; 璧勬簮鍒╃敤鐜?< 80% |
| **渚濊禆** | WBS-5.9 (椤跺眰 RTL 瀹屾暣) |
| **浼拌宸ユ椂** | 5 澶?|
| **璐ｄ换浜?* | Dev + PE |

### 6.3 WBS-5.11 CDC 楠岃瘉涓庣害鏉?(WBS-5-D.3)

| 灞炴€?| 鍐呭 |
|------|------|
| **WBS 缂栧彿** | 5-D.3 |
| **浠诲姟鎻忚堪** | Vivado report_cdc 鐢熸垚 CDC 鎶ュ憡锛岄獙璇佸叏閮?CDC 璺緞宸叉纭悓姝?|
| **瀛愪换鍔?* | (1) 杩愯 report_cdc -details; (2) 瀹℃煡鏈悓姝ヨ矾寰勫苟鍒嗛厤鍚屾鏂规硶; (3) 鍐欏叆 `constraints/cdc_timing.xdc`; (4) 杈撳嚭 CDC 鎶ュ憡鏂囨。 |
| **楠屾敹鏍囧噯** | CDC 鎶ュ憡 0 unsynchronized paths; 鎵€鏈夊姣旂壒 CDC 璇嗗埆骞舵爣娉?handshake/fifo 鍚屾; 鏂囨。鍖?|
| **渚濊禆** | WBS-5.10 (缁煎悎閫氳繃) |
| **浼拌宸ユ椂** | 2 澶?|
| **璐ｄ换浜?* | SEC-01 |

### 6.4 WBS-5.12 浠ｇ爜瑕嗙洊鐜囬噺鍖栭獙璇?(WBS-5-D.4)

| 灞炴€?| 鍐呭 |
|------|------|
| **WBS 缂栧彿** | 5-D.4 |
| **浠诲姟鎻忚堪** | XSim 瑕嗙洊鐜囨敹闆嗭細琛岃鐩栫巼 鈮?95%銆佸垎鏀鐩栫巼 鈮?95%銆丗SM 瑕嗙洊鐜?= 100% |
| **瀛愪换鍔?* | (1) 鍦?`run_xsim_tdd.py` 澧炲姞 `xelab -coverage all` + `xcrg` 鎸囦护; (2) 鍏ㄩ噺鍥炲綊鏀堕泦瑕嗙洊鐜? (3) 鐢熸垚瑕嗙洊鐜囨姤鍛? (4) 鏈鐩栧垎鏀牴鍥犲垎鏋愬強 TB 琛ュ厖 |
| **楠屾敹鏍囧噯** | 琛岃鐩?鈮?95%, 鍒嗘敮瑕嗙洊 鈮?95%, FSM 瑕嗙洊 = 100% |
| **渚濊禆** | Part A/B/C 妯″潡 TB 瀹屾垚 |
| **浼拌宸ユ椂** | 2 澶?|
| **璐ｄ换浜?* | VER-01 |

---

## 7. Part E: 鏂囨。涓庨仐鐣欓」璇︾粏 WBS

### 7.1 WBS-5.13 鐢ㄦ埛鎵嬪唽 (WBS-5-E.1)

| 灞炴€?| 鍐呭 |
|------|------|
| **WBS 缂栧彿** | 5-E.1 |
| **浠诲姟鎻忚堪** | 缂栧啓 MAC_10G IP 鐢ㄦ埛鎵嬪唽锛屽惈锛氭杩?鏋舵瀯/鎺ュ彛淇″彿/瀵勫瓨鍣ㄦ槧灏?閰嶇疆娴佺▼/鍏稿瀷鐢ㄤ緥/FAQ |
| **鍙傝€?* | Mac_1G User_Manual 缁撴瀯銆丏D 鍏ㄩ儴绔犺妭銆丆SR 瀵勫瓨鍣ㄦ槧灏勮〃锛圖D 搂5.5锛?|
| **杈撳嚭** | `docs/User_Manual.md` |
| **渚濊禆** | CSR 缁撴瀯绋冲畾锛圖D 搂5.5 宸插畬鍠勶級 |
| **浼拌宸ユ椂** | 3 澶?|
| **璐ｄ换浜?* | DOC-01 |

### 7.2 WBS-5.14 闆嗘垚鎵嬪唽 (WBS-5-E.2)

| 灞炴€?| 鍐呭 |
|------|------|
| **WBS 缂栧彿** | 5-E.2 |
| **浠诲姟鎻忚堪** | 缂栧啓闆嗘垚鎵嬪唽锛欼P 渚嬪寲妯℃澘銆佹椂閽?澶嶄綅杩炴帴鍥俱€佺害鏉熸枃浠惰鏄庛€乂ivado 宸ョ▼鍒涘缓姝ラ銆佽皟璇曟寚鍗?|
| **鍙傝€?* | mac_10g_top 渚嬪寲鎺ュ彛銆乸ma_gtys_wrapper GTY 閰嶇疆銆乆DC 绾︽潫鏂囦欢 |
| **杈撳嚭** | `docs/Integration_Guide.md` |
| **渚濊禆** | WBS-5.9 (椤跺眰鎺ュ彛绋冲畾) + WBS-5.10 (缁煎悎 Tcl 鑴氭湰灏辩华) |
| **浼拌宸ユ椂** | 2.5 澶?|
| **璐ｄ换浜?* | DOC-01 |

### 7.3 WBS-5.15 閬楃暀 Issue 鏀跺壊 + MIN-DEC-02 (WBS-5-E.3)

| 灞炴€?| 鍐呭 |
|------|------|
| **WBS 缂栧彿** | 5-E.3 |
| **浠诲姟鎻忚堪** | 閫愭潯璇勪及 Issue_Log 涓?25 鏉?Open Issue锛屽叧闂凡鑷姩瑙ｅ喅鎴栦笉鍐嶉€傜敤鐨勶紝鏍囪浠嶅緟澶勭悊鐨勶紱瀹屾垚 MIN-DEC-02锛坉ecoder xgmii_valid_o 绔彛琛ュ厖 + block_valid_i鈫抮x_valid_i 閲嶅懡鍚嶏級 |
| **瀛愪换鍔?* | (1) MIN-DEC-02 RTL 淇敼锛坉ecoder 澧炲姞 xgmii_valid_o 绔彛锛岀粺涓€鍛藉悕锛? (2) Issue 鍒嗙被鏀跺壊锛堥€傞厤 10G 鍚庡凡瑙ｅ喅/涓嶅啀閫傜敤/浠嶉渶璺熻釜锛? (3) Issue_Log 缁熻鏇存柊 |
| **杈撳嚭** | 鏇存柊鍚庣殑 `rtl/pcs/pcs_64b66b_dec.sv`, `docs/Issue_Log.md` |
| **渚濊禆** | 鏃?|
| **浼拌宸ユ椂** | 2 澶?|
| **璐ｄ换浜?* | DEV-02 / QA-01 |

---

## 8. 鎵规鍒掑垎涓庡叧閿矾寰?
### 8.1 鎵规鍒掑垎

| 鎵规 | 鍐呭 | WBS | 宸ユ湡 | 骞惰搴?|
|------|------|-----|------|--------|
| **Batch 1** (Week 1) | gearbox + ber_monitor + elastic_buffer (Part A) | 5-A.1~3 | 5 澶?| 3 妯″潡鍙苟琛?|
| **Batch 2** (Week 2) | pcs_pma_wrapper + phy_adapt_10g (Part B) | 5-B.1~2 | 5 澶?| 渚濊禆 Batch 1 鎺ュ彛 |
| **Batch 3** (Week 3) | wdt_hb_monitor + thermal_protect + clock_monitor (Part C) | 5-C.1~3 | 5 澶?| 3 妯″潡鍙苟琛?|
| **Batch 4** (Week 4) | mac_10g_top 瀹屾暣闆嗘垚 + 閬楃暀 Issue 鏀跺壊 | 5-D.1 + 5-E.3 | 5 澶?| 渚濊禆 Batch 2+3 |
| **Batch 5** (Week 5) | Vivado 缁煎悎 + 鏃跺簭鏀舵暃 + CDC 楠岃瘉 + 瑕嗙洊鐜?| 5-D.2~4 | 5 澶?| 渚濊禆 Batch 4 |
| **Batch 6** (Week 6) | 鐢ㄦ埛鎵嬪唽 + 闆嗘垚鎵嬪唽 + 璇勫鍑嗗 | 5-E.1~2 | 5 澶?| 渚濊禆 Batch 5 缁煎悎缁撴灉 |

### 8.2 鍏抽敭璺緞鍒嗘瀽

```
Batch 1 (gearbox) 鈹€鈹€鈻?Batch 2 (pcs_pma_wrapper) 鈹€鈹€鈻?Batch 4 (mac_10g_top) 鈹€鈹€鈻?Batch 5 (缁煎悎) 鈹€鈹€鈻?Batch 6 (鏂囨。)
               5d                          5d                           4d                    5d                 5d
                                                                                                       
               Batch 1 (ber_monitor) 鈹€鈹€鈻?Batch 3 (鍙潬鎬? 鈹€鈹€鈻?Batch 4 鈹€鈹€鈻?...                          
               (骞惰)                      (骞惰, 鏃犱緷璧?      (姹囧悎)                                    

鍏抽敭璺緞鎬婚暱: 5 + 5 + 4 + 5 + 5 = 24 宸ヤ綔鏃?鈮?5 鍛?```

**鍏抽敭璺緞璇存槑**锛?- gearbox 鏄?pcs_pma_wrapper 鐨勭‖渚濊禆锛堢鍙ｅ畾涔夛級锛宲cs_pma_wrapper 鏄?mac_10g_top 鐨勭‖渚濊禆
- 鍙潬鎬фā鍧楋紙Batch 3锛変笌 Part B 鏃犱緷璧栵紝鍙笌 Batch 2 骞惰锛屼笉澧炲姞鍏抽敭璺緞
- 缁煎悎锛圔atch 5锛夋槸鏁翠釜 Phase 5 鐨勬渶缁堥獙璇佽妭鐐癸紝闃诲鏂囨。浜や粯鐨勬椂搴忔暟鎹?- 鎬诲叧閿矾寰?24 澶?+ 1 鍛?buffer = 6 鍛ㄨ鍒掞紝鍚泦鎴?Buffer 鍚堢悊

### 8.3 璇勫鑺傜偣

| 鑺傜偣 | 鏃堕棿 | 鍐呭 | 闂ㄧ鏉′欢 |
|------|------|------|----------|
| **R5-1** | Week 2 鏈?| PCS 鏈畬鎴愭ā鍧?+ PCS/PMA 闆嗘垚璇勫 | Part A + B 鍏ㄩ儴妯″潡 TDD 涓夋 commit + XSim PASS |
| **R5-2** | Week 4 鏈?| 鍙潬鎬?+ 椤跺眰闆嗘垚璇勫 | Part C + D.1 瀹屾垚锛宮ac_10g_top 鍏ㄩ摼璺幆鍥?TB PASS |
| **R5-3** | Week 6 鏈?| Phase 5 鏈€缁堣瘎瀹★紙M5 閲岀▼纰戯級 | 缁煎悎 WNS鈮? + CDC 鎶ュ憡 0 unsync + 瑕嗙洊鐜団墺95% + 鏂囨。瀹屾暣 |

---

## 9. 椋庨櫓绠＄悊琛?
| 缂栧彿 | 椋庨櫓鎻忚堪 | 绫诲瀷 | 姒傜巼 | 褰卞搷 | 缂撹В鎺柦 | 鐘舵€?|
|------|---------|------|------|------|---------|------|
| **RISK-5-01** | gearbox 66:32 闈炴暣鏁版瘮浣嶅杞崲閫昏緫澶嶆潅锛孯X 渚?66 鍊欓€夊亸绉婚獙璇佸彲鑳介仐婕忚竟鐣?case | 鎶€鏈?| M | H | 鍩轰簬 DD 搂5 鏃跺簭娉㈠舰缂栧啓 TB锛岃鐩?66 鍋忕Щ鍏ㄩ噺 + 鍧楄竟鐣屾姈鍔?scenario锛涘弬鑰?Clause 49 gearbox ratio 缁忛獙 | Open |
| **RISK-5-02** | pcs_pma_wrapper 12 妯″潡渚嬪寲灞傛娣憋紝淇″彿瀵归綈瀹规槗鍑洪敊锛坴alid 鎻℃墜閾炬柇瑁傘€乧lk/rst_n 涓嶄竴鑷达級 | 闆嗘垚 | M | H | DD 搂9 鏁版嵁娴佸浘閫愪俊鍙峰鐓э紱TB 澧炲姞鏂█楠岃瘉鍏ㄨ矾寰?valid 鎻℃墜瀹屾暣鎬э紱LL-028 fullchain 闆嗘垚鏁欒澶嶇敤 | Open |
| **RISK-5-03** | 322MHz 鏃跺簭闂悎涓嶇‘瀹氭€э紙PCS 鍐呴儴閫昏緫娣卞害 + GTY 瀵规帴璺緞寤惰繜锛夛紝缁煎悎 WNS 鍙兘涓鸿礋 | 鏃跺簭 | H | H | 缁煎悎-->璇嗗埆鍏抽敭璺緞-->娴佹按绾挎媶鍒嗭紙LL-NBA-01 NBA 绔炰簤缁忛獙锛夛紱鎻愬墠璇勪及 gearbox/elastic_buffer 缁勫悎閫昏緫娣卞害 | Open |
| **RISK-5-04** | 5 涓椂閽熷煙 CDC 璺緞澶嶆潅锛屽姣旂壒 CDC 閬楁紡椋庨櫓锛堝弬鑰?ISS-002 鏍瑰洜锛?| 瀹夊叏 | M | H | CDC 绛栫暐鐭╅樀锛圛SS-003 鏂规閫愯矾寰勫垎閰嶅悓姝ユ柟娉曪級锛沄ivado report_cdc 鍏ㄨ鐩栭獙璇侊紱澶嶇敤 cdc_handshake_sync | Open |
| **RISK-5-05** | elastic_buffer 卤100ppm 棰戠巼鍋忓樊浠跨湡闇€瑕侀暱鏃堕棿杩愯锛?^16 鍛ㄦ湡 脳 100ppm 鈮?6.5脳10^8 鍛ㄦ湡锛夛紝浠跨湡鏃堕棿鎴愭湰楂?| 楠岃瘉 | M | M | 缂╃煭绐楀彛鍙傛暟鐢ㄤ簬鍔熻兘楠岃瘉锛堝 2^10 鍛ㄦ湡锛夛紱鍏ㄨ妯￠獙璇佺敤蹇€熼鐜囧亸宸敞鍏ワ紙TB 涓姩鎬佽皟鏁磋鏃堕挓鍛ㄦ湡锛?| Open |
| **RISK-5-06** | phy_adapt_10g XGMII DDR 鎺ュ彛鍦ㄧ函 RTL 浠跨湡涓棤娉曞缓妯＄湡瀹炲弻杈规部鏃跺簭锛屼粎鑳介獙璇侀€昏緫鍔熻兘 | 楠岃瘉 | L | M | 鍔熻兘楠岃瘉鐢ㄦ墜宸ュ弻杈规部浠跨湡锛坧osedge/negedge 鏁版嵁鍒嗙锛夛紱鏃跺簭楠岃瘉鎺ㄨ繜鑷崇‖浠舵祴璇?| Open |
| **RISK-5-07** | mac_10g_top 鍏ㄩ摼璺泦鎴?TB 瑙勬ā澶э紙20+ 妯″潡锛夛紝XSim 缂栬瘧/杩愯鍙兘瓒呮椂鎴栧唴瀛樻孩鍑?| 宸ュ叿 | M | H | 鍒嗘壒闆嗘垚锛堝厛 PCS-only TB鈫扨CS+PMA TB鈫掑叏閾捐矾 TB锛夛紱LL-029 XSim 鎬ц兘浼樺寲缁忛獙锛?O3 缂栬瘧閫夐」锛?| Open |
| **RISK-5-08** | Issue_Log 25 鏉?Open 涓儴鍒嗕负 Phase 1/2 璁捐闃舵棰勫～锛圛SS-001~015锛夛紝10G 瀹為檯瀹炵幇宸插亸绂诲師鍋囪锛岄渶閫愭潯閲嶆柊璇勪及 | 绠＄悊 | M | L | WBS-5-E.3 鍗曠嫭瀹夋帓 2 澶?Issue 鏀跺壊浠诲姟锛汭ssue 鍒嗙被锛氳嚜鍔ㄨВ鍐?涓嶅啀閫傜敤/浠嶉渶璺熻釜 | Open |

**寤剁画鑷?Phase 4 鐨勯仐鐣欓闄?*锛?
| 缂栧彿 | 椋庨櫓鎻忚堪 | Phase 4 鐘舵€?| Phase 5 澶勭悊 |
|------|---------|-------------|-------------|
| RISK-4-01 | GTY 纭欢楠岃瘉 | Open 鈫?Phase 6 | 缁煎悎闃舵鐢?behavioral model锛岀‖浠堕獙璇佹帹杩熻嚦 Phase 6 |
| RISK-4-02 | 322MHz 鏃跺簭闂悎 | Open 鈫?Phase 5 | 绾冲叆 RISK-5-03锛屽湪缁煎悎杩唬涓鐞?|
| RISK-4-04 | MDIO Clause 45 鍏煎鎬?| Open 鈫?Phase 7 | 鎺ㄨ繜鑷充笂鏉块獙璇?|

---

## 10. 璐ㄩ噺鐩爣

### 10.1 Done Definition (姣忎釜 WBS 妯″潡)

| 缁村害 | 鏍囧噯 | 楠岃瘉鏂规硶 |
|------|------|----------|
| **TDD 鍚堣** | RED鈫扜REEN鈫扲EFACTOR 涓夋鐙珛 commit锛屼弗绂?mega-commit | `git log --oneline` 閫愭ā鍧楁鏌?|
| **娴嬭瘯瑕嗙洊** | 鎵€鏈?TC 鍦?XSim PASS锛屾棤 FAIL/SKIP | `run_xsim_tdd.py` 鍥炲綊鑴氭湰 |
| **SVA 瑕嗙洊** | 鍏抽敭灞炴€у叏瑕嗙洊锛堟帴鍙ｅ崗璁?FSM 瀹夊叏/鏁版嵁瀹屾暣鎬э級 | SVA 0-failure 鏂█鎶ュ憡 |
| **浠ｇ爜瑙勮寖** | SystemVerilog IEEE 1800-2017锛宎lways_ff/always_comb 瑙勮寖浣跨敤 | Code Review |
| **鏂囨。鍚屾** | MI 缂栧彿鐧昏銆丩L 缁忛獙璁板綍銆丏D 鎺ュ彛琛ㄥ悓姝?| MI Log / LL Log / DD 鏇存柊 |
| **Issue 鑱斿姩** | 淇鐨?Issue 鍦?Issue_Log 涓爣璁?Closed 鎴?Link 鍒?commit | Issue_Log.md |

### 10.2 闃舵璐ㄩ噺闂ㄧ (QG)

| 缂栧彿 | 闂ㄧ椤?| 闃堝€?| 楠岃瘉闃舵 |
|------|--------|------|----------|
| **QG-01** | 琛岃鐩栫巼 | 鈮?95% | Batch 5 鏈?(WBS-5-D.4) |
| **QG-02** | 鍒嗘敮瑕嗙洊鐜?| 鈮?95% | Batch 5 鏈?|
| **QG-03** | FSM 瑕嗙洊鐜?| = 100% | Batch 5 鏈?|
| **QG-04** | 缁煎悎 Error | 0 | Batch 5 涓?(WBS-5-D.2) |
| **QG-05** | 缁煎悎 WNS/WHS | 鈮?0ns | Batch 5 鏈?|
| **QG-06** | CDC unsynchronized paths | 0 | Batch 5 鏈?(WBS-5-D.3) |
| **QG-07** | Lint / synth_design Error | 0 | Batch 5 涓?|
| **QG-08** | TDD commit 鍚堣 | 100% 涓夋鐙珛 | 姣忎釜璇勫鑺傜偣 |
| **QG-09** | SVA 0-failure | 鍏ㄩ儴 PASS | 姣忎釜妯″潡 REFACTOR 闃舵 |

### 10.3 寰敼杩涚洰鏍?
| MI 缂栧彿鑼冨洿 | MI-029 ~ MI-050 | 棰勮鏂板 22 鏉?|
| LL 缂栧彿鑼冨洿 | LL-031 ~ LL-052 | 棰勮鏂板 22 鏉?|

---

## 11. 鐩戠潱璁″垝

### 11.1 鐙珛 QA 瀹¤

| 瀹¤鐐?| 鏃堕棿 | 瀹¤鍐呭 |
|--------|------|---------|
| **QA-5-1** | 姣忎釜 Batch 缁撴潫 | 閫愭ā鍧?TDD commit 鍚堣瀹¤锛堜笁娈电嫭绔?history锛?|
| **QA-5-2** | R5-1 鑺傜偣 | Part A+B 妯″潡 SVA 瀹屾暣鎬с€乀B 瑕嗙洊鐜囥€佹帴鍙ｄ竴鑷存€?|
| **QA-5-3** | R5-2 鑺傜偣 | 鍏ㄩ摼璺泦鎴?TB 鍥炲綊銆両ssue 鏀跺壊瀹¤ |
| **QA-5-4** | R5-3 鑺傜偣 | 缁煎悎鎶ュ憡瀹¤銆丆DC 鎶ュ憡瀹¤銆佹枃妗ｅ畬鏁存€?|

### 11.2 鐙珛 Test 瀹¤

| 瀹¤鐐?| 鏃堕棿 | 瀹¤鍐呭 |
|--------|------|---------|
| **TEST-5-1** | 姣忔ā鍧?REFACTOR | TB 鐢ㄤ緥鍏呭垎鎬э紙姝ｅ父+寮傚父+杈圭晫+闅忔満锛?|
| **TEST-5-2** | Batch 4 | 鍏ㄩ摼璺泦鎴?TB 鍦烘櫙瑕嗙洊锛堟甯稿抚鏀跺彂/PAUSE/鐜洖/閿欒娉ㄥ叆/CDC 鍘嬪姏锛?|

### 11.3 鐙珛 Security 瀹¤

| 瀹¤鐐?| 鏃堕棿 | 瀹¤鍐呭 |
|--------|------|---------|
| **SEC-5-1** | Batch 3 瀹屾垚 | 鍙潬鎬фā鍧?failsafe 鏈哄埗瀹屾暣鎬?|
| **SEC-5-2** | Batch 5 瀹屾垚 | CDC 鎶ュ憡瀹¤锛坲nsynchronized paths銆佸姣旂壒 CDC 鍚屾鏂规硶鍒嗛厤锛?|
| **SEC-5-3** | Batch 5 瀹屾垚 | 澶嶄綅鏍戝畬鏁存€э紙鎵€鏈夊煙鐙珛 reset_sync锛?|

### 11.4 PM 杩涘害璺熻釜

| 璺熻釜鐐?| 鏃堕棿 | 鍐呭 |
|--------|------|------|
| **PM-5-1** | 姣忓懆涓€ | Sprint 杩涘害鏇存柊銆侀闄╃姸鎬佸埛鏂般€両ssue 鐘舵€佸埛鏂?|
| **PM-5-2** | 姣忎釜閲岀▼纰?| 瀹為檯 vs 璁″垝宸ユ湡鍋忓樊鍒嗘瀽銆乥uffer 娑堣€楃姸鎬?|

---

## 12. 鏂囨。缁撴瀯绱㈠紩

| 鏂囨。 | 璺緞 | 鐘舵€?| Phase 5 鎿嶄綔 |
|------|------|------|-------------|
| 寮€鍙戣鍒?| `docs/Development_Plan.md` | V1.1 | 杩藉姞 Phase 5 瀹為檯 vs 璁″垝宸紓璇存槑 |
| 璇︾粏璁捐 | `docs/Detailed_Design.md` | V0.1 | 鍚屾 Part A/B/C 妯″潡瀹炵幇缁嗚妭 + MIN-DEC-01 閬楃暀 DD 淇 |
| Issue Log | `docs/Issue_Log.md` | V1.4 | 鏀跺壊 25 Open鈫掕瘎浼板垎绫?|
| 缁忛獙鏁欒搴?| `docs/Lessons_Learned.md` | 鍚?LL-030 | 鏂板 LL-031~052 |
| 寰敼杩涙棩蹇?| `docs/Micro_Improvement_Log.md` | 鍚?MI-028 | 鏂板 MI-029~050 |
| Phase 4 寮€鍙戣鍒?| `docs/Phase4_Development_Plan.md` | V1.0 | 褰掓。锛堜笉鍐嶄慨鏀癸級 |
| Phase 4 瀹℃煡鎶ュ憡 | `docs/Review_Report_Phase4.md` | V1.0 | 褰掓。锛堜笉鍐嶄慨鏀癸級 |
| **Phase 5 寮€鍙戣鍒?* | **`docs/Phase5_Development_Plan.md`** | **V1.0** | **鏈枃妗?* |
| 鐢ㄦ埛鎵嬪唽 | `docs/User_Manual.md` | 寰呭垱寤?| WBS-5-E.1 |
| 闆嗘垚鎵嬪唽 | `docs/Integration_Guide.md` | 寰呭垱寤?| WBS-5-E.2 |
| CDC 鎶ュ憡 | `docs/CDC_Report_Phase5.md` | 寰呭垱寤?| WBS-5-D.3 |
| 瑕嗙洊鐜囨姤鍛?| `docs/Coverage_Report_Phase5.md` | 寰呭垱寤?| WBS-5-D.4 |
| Phase 5 瀹℃煡鎶ュ憡 | `docs/Phase5_Review_Report.md` | 寰呭垱寤?| 闃舵鏈?|

---

## 13. 鐗堟湰璁板綍

| 鏃ユ湡 | 鐗堟湰 | 鍙樻洿璇存槑 | 浣滆€?|
|------|------|---------|------|
| 2026-08-11 | V1.0 | Phase 5 寮€鍙戣鍒掑垵濮嬬増鏈紝瑕嗙洊 5 閮ㄥ垎 15 涓?WBS銆? 鎵规銆? 鏉￠闄┿€? 椤硅川閲忛棬绂?| File Agent |

---

> **渚濇嵁鏍囧噯**: GJB 2786A-2009 / GJB 438C-2021 / GJB 5000A-2008 ML3 / GJB 546A-2020 / GJB 7400-2011 / IEEE 802.3-2022
>
> **鍏宠仈鏂囨。**:
> - [寮€鍙戣鍒?V1.1](C:\work\MAC_10G\docs\Development_Plan.md)
> - [璇︾粏璁捐](C:\work\MAC_10G\docs\Detailed_Design.md)
> - [Phase 4 瀹℃煡鎶ュ憡](C:\work\MAC_10G\docs\Review_Report_Phase4.md)
> - [Issue Log](C:\work\MAC_10G\docs\Issue_Log.md)
> - [缁忛獙鏁欒搴揮(C:\work\MAC_10G\docs\Lessons_Learned.md)
>
> *锛圥hase 5 璁″垝鏄姩鎬佹枃妗ｏ紝闅忓紑鍙戣凯浠ｆ寔缁洿鏂般€傚缓璁瘡涓?Batch 缁撴潫鍚庡埛鏂拌繘搴︿笌椋庨櫓鐘舵€併€傦級*
> *锛堝唴瀹圭敱AI鐢熸垚锛屼粎渚涘弬鑰冿級*
