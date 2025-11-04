项目名称：DEE-AES256-CTR - 高性能通用CTR模式加解密引擎

1. 目标概述
- 算法：AES-256 CTR（NIST SP 800-38A）。
- 性能目标：加密≥7 GB/s、解密≥15 GB/s；512KB 平均延迟≤70µs。
- 工艺假设：TSMC N6，fmax 目标 1 GHz。

2. 功能与接口
- Key on-the-fly：每个数据包首拍携带 Key(256b)。
- IV 提供：由 APB 配置固定 IV(128b)，在每包 SOF 生效。
- 数据接口：AXI4-Stream `s_axis_*`/`m_axis_*`，位宽默认 256b（可参数化）。
- 元数据承载：不使用 TUSER；采用“包内前缀头（首拍即 Key）+ `tlast` 结尾”。
- 控制接口：APB（当前实现），用于 enable、并行度、IV 寄存、状态读取。

3. 架构要点
- `axis_packet_router`：首拍提取 Key；payload 从第二拍开始直通；输出 SOF/EOF。
- `aes_key_expand_256`：在 SOF 时一次性展开 15 组轮密钥（1920b 总线），保持有效直至下次 SOF。
- `ctr_keystream_gen`：在 SOF 装载 APB IV，按 lane 并行计数，每拍产出 `DATA_W` 宽 keystream，与 payload 握手对齐。
- `aes256_core`：使用预展开轮密钥，一拍组合完成 14 轮（后续可分段流水）。
- `XOR Mixer`：`ciphertext = plaintext XOR keystream`（解密同式）。

4. 时序与吞吐（摘要）
- 1 GHz 下，DATA_W=256b → ≈32 GB/s；可扩展至 512b/1024b。
- 计数器按 128b 整数递增（禁止 38D/GCM 首块保留规则）。

5. 测试与交付
- Testbench：包含 NIST SP 800-38A AES-256 CTR 向量（首拍 Key、APB IV）。
- 交付物：
  1) 可综合 Verilog 源码（`rtl/`）  2) 微架构文档（`docs/ARCH.md`）
  3) 自校验 TB（`tb/`）  4) 约束样例（`constraints/DEE_AES256_CTR.sdc`）
  5) 一键仿真脚本（VCS：`scripts/run_vcs.sh`，清单 `sim/filelist.f`）

