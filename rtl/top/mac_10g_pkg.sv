//=============================================================================
// mac_10g_pkg.sv — MAC_10G 公共参数包
// 项目: MAC_10G Phase 1
// 包含: 10G相关常量、typedef、全局参数
//=============================================================================

`ifndef MAC_10G_PKG_SV
`define MAC_10G_PKG_SV

package mac_10g_pkg;

    //=========================================================================
    // 全局数据宽度参数
    //=========================================================================
    localparam int DATA_WIDTH    = 64;   // 内部数据路径位宽 (64-bit XGMII)
    localparam int CTRL_WIDTH    = 8;    // 控制字节位宽 (8-bit per 64-bit)
    localparam int KEEP_WIDTH    = 8;    // AXI4-Stream tkeep位宽
    localparam int ADDR_WIDTH    = 12;   // CSR地址位宽 (4KB空间)
    localparam int DATA32_WIDTH  = 32;   // AXI4-Lite数据位宽
    localparam int FIFO_WIDTH    = 72;   // FIFO打包位宽 (64+8)

    //=========================================================================
    // 时钟频率参数
    //=========================================================================
    localparam real XGMII_CLK_FREQ_MHZ = 156.25;  // XGMII时钟频率
    localparam int   XGMII_CLK_PERIOD_NS = 6;     // 近似周期

    //=========================================================================
    // 帧相关参数
    //=========================================================================
    localparam int MAX_FRAME_SIZE   = 16384;  // Jumbo Frame最大字节数
    localparam int MIN_FRAME_SIZE   = 64;     // 最小帧长
    localparam int MIN_IFG_BYTES    = 5;      // 最小帧间隙 (10G)

    //=========================================================================
    // FIFO深度参数
    //=========================================================================
    localparam int TX_FIFO_DEPTH    = 4096;  // TX FIFO深度 (64-bit)
    localparam int RX_FIFO_DEPTH    = 32768; // RX FIFO深度 (64-bit)

    //=========================================================================
    // 地址过滤参数
    //=========================================================================
    localparam int ADDR_FILTER_ENTRIES = 16; // CAM地址过滤条目数

    //=========================================================================
    // 复位/同步参数
    //=========================================================================
    localparam int SYNC_FF_STAGES   = 2;     // 同步链级数

    //=========================================================================
    // 枚举类型定义
    //=========================================================================
    // MAC工作模式
    typedef enum logic [1:0] {
        MAC_MODE_10G   = 2'b00,
        MAC_MODE_1G    = 2'b01,
        MAC_MODE_100M  = 2'b10,
        MAC_MODE_LOOP  = 2'b11
    } mac_mode_t;

    // 流控模式
    typedef enum logic [1:0] {
        FLOW_CTRL_NONE = 2'b00,
        FLOW_CTRL_PAUSE = 2'b01,
        FLOW_CTRL_PFC  = 2'b10
    } flow_ctrl_mode_t;

    //=========================================================================
    // 结构体定义
    //=========================================================================
    // AXI4-Stream 64-bit 数据帧
    typedef struct packed {
        logic [DATA_WIDTH-1:0]  data;
        logic [KEEP_WIDTH-1:0]  keep;
        logic                   last;
    } axis_frame_t;

    // CSR寄存器访问结构
    typedef struct packed {
        logic [ADDR_WIDTH-1:0]  addr;
        logic [DATA32_WIDTH-1:0] wdata;
        logic [3:0]             wstrb;
        logic                   wr_en;
        logic                   rd_en;
    } csr_req_t;

endpackage : mac_10g_pkg

`endif // MAC_10G_PKG_SV
