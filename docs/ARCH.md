DEE-AES256-CTR 微架构设计文档

1. 概述
本设计实现符合 NIST SP 800-38A 通用 CTR 模式的 AES-256 流式加解密引擎。性能目标：加密≥7 GB/s、解密≥15 GB/s；对 512KB 数据块平均处理延迟≤70µs。支持 per-packet 动态密钥（Key on-the-fly），IV 由 APB 配置。工艺假设：TSMC N6，fmax 目标 1 GHz。

2. 顶层接口
- 数据路径：独立 AXI4-Stream 输入 `s_axis_*` 与输出 `m_axis_*`，数据位宽建议 256b（可参数化）。
- 元数据：取消 TUSER。采用“包内前缀头”方案：包首拍携带 Key(256b)，第二拍携带 IV(128b)；包尾由 `tlast` 指示。
- 控制路径：APB（当前实现），用于使能、并行度、IV 设置与状态读取。

3. 数据流与功能块
- Packet Router：在包首拍提取 `key[255:0]`，第二拍提取 `iv[127:0]`，在进入 payload 首拍产生 SOF；payload 从第三拍开始直通；EOF 由 `tlast` 判定。
- Key Manager：维护当前包 Key，支持 on-the-fly 切换；驱动 KeyExpand-256 生成轮密钥（可按需/延迟展开）。
- CTR Keystream Gen：根据 `iv || counter` 生成每块 128b keystream；计数器按 38A 规范对 128-bit 计数器整体做大端整数递增（右端进位）。
- AES-256 Core：对计数块进行 AES-ECB 加密以产生 keystream（CTR不直接加密明文），流水深度可配置；为满足 256b/周期，采用并行多路（2×128b）或核内 256b 宽化。
- XOR Mixer：`ciphertext = plaintext XOR keystream`（解密同式）。
- AXIS RegSlice / Skid Buffer：消除握手气泡，保障满速数据通路。

4. 时序与性能预算
- 时钟目标：1 GHz（TSMC N6 假设）。
- 并行度：默认 DATA_W=256b（2×128b lane）。
- 吞吐估算：256b × 1GHz ≈ 32 GB/s（已满足目标）。必要时可扩展至 512b/1024b。
- 延迟：由数据/控制切片与 AES 组合/流水段决定；对 512KB 满流水处理可满足 70µs 以内。

5. 关键实现细节
- 计数器递增：遵循 38A 通用 CTR，128-bit 计数值按大端整数递增；禁止 38D/GCM 的保留首块规则。
- Key on-the-fly：每个包 SOF 时从包头加载 Key 与 IV；KeyExpand 在 SOF 后一次性展开 15 组轮密钥。
- 回压与边界：SOF 对齐拍边界；EOF 可非整块，`tkeep` 控制最后一个拍有效字节。
- 对齐与跨包：包内计数器连续递增；跨包重置到新 IV 起点。

6. 模块划分
- `dee_aes256_ctr_top.v`：顶层封装，参数化数据宽度、接口选择。
- `axis_packet_router.v`：首拍 Key 提取、payload 直通、SOF/EOF 生成。
- `ctr_keystream_gen.v`：IV/Counter 维护、并行计数块与对齐握手。
- `aes_key_expand_256.v`：AES-256 15 组轮密钥 on-the-fly 展开。
- `aes256_core.v`：AES-ECB 加密核（仅用于 keystream）。
- `axis_register_slice.v`：握手寄存切片。
- `apb_regs.v`：控制与状态寄存（enable/parallel_lanes/IV）。

7. 自检与测试
- Testbench：
  - NIST SP 800-38A CTR（AES-256）向量验证（首拍 Key + APB IV）。
  - 多包/多拍、回压与 `tkeep` 非整块场景。

8. 版本与扩展
- 初版提供 256b/512b/1024b 参数化位宽与并行度 N。后续根据综合结果选型。

9. 约束与脚本
- 约束：`constraints/DEE_AES256_CTR.sdc`（clk=1GHz，pclk=100MHz，基础 I/O 时序）。
- 仿真：`scripts/run_vcs.sh` 一键编译运行；文件清单 `sim/filelist.f`。


10. 接口时序图（合并）
```
cycle         : |   n  |  n+1 |  n+2 |  n+3 |  n+4 |  n+5 |  n+6 |

clk           :    ┌─┐    ┌─┐    ┌─┐    ┌─┐    ┌─┐    ┌─┐    ┌─┐
                 ──┘ └────┘ └────┘ └────┘ └────┘ └────┘ └────┘ └

rst_n         :  ────────────────────────────────1────────────────

s_axis_tvalid :  |  1  |   1  |   1  |   1  |   0  |   1  |   1  |
s_axis_tready :  |  1  |   1  |   1  |   1  |   1  |   0  |   1  |
s_axis_tdata  :  | KEY |   IV |   P0 |   P1 |   -  |   P2 |   P3 |
s_axis_tkeep  :  |  FF |   FF |   FF |   FF |   -  |   FF |   0F |
s_axis_tlast  :  |  0  |   0  |   0  |   1  |   -  |   0  |   1  |

m_axis_tvalid :  |  0  |   0  |   1  |   1  |   0  |   0  |   1  |
m_axis_tready :  |  1  |   1  |   0  |   1  |   1  |   1  |   1  |
m_axis_tdata  :  |  -  |   -  |   C0 |   C1 |   -  |   -  |   C2 |
m_axis_tkeep  :  |  -  |   -  |   FF |   FF |   -  |   -  |   0F |
m_axis_tlast  :  |  -  |   -  |   0  |   1  |   -  |   -  |   1  |

pclk          :    ┌──────┐      ┌──────┐      ┌──────┐      
                 ──┘      └──────┘      └──────┘      └──────

presetn       :  ────────────────────────────────1────────────────

psel          :  |  0  |   1  |   0  |   0  |   0  |   0  |   0  |
penable       :  |  0  |   1  |   0  |   0  |   0  |   0  |   0  |
pwrite        :  |  0  |   1  |   0  |   0  |   0  |   0  |   0  |
paddr[15:0]   :  |  0  | 0x00 |   0  |   0  |   0  |   0  |   0  |
pwdata[31:0]  :  |  0  | ENABLE|  0  |   0  |   0  |   0  |   0  |
prdata[31:0]  :  |  0  |   0  |   0  |   0  |   0  |   0  |   0  |
pready        :  |  1  |   1  |   1  |   1  |   1  |   1  |   1  |
```
