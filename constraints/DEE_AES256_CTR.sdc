# SDC for dee_aes256_ctr_top (TSMC N6 assumption)

# ========= Core Clocks =========
create_clock -name core_clk -period 1.000 [get_ports clk]       ;# 1.0 ns = 1 GHz
create_clock -name apb_clk  -period 10.000 [get_ports pclk]     ;# 10 ns = 100 MHz

# ========= Reset (async) =========
set_false_path -from [get_ports rst_n]
set_false_path -from [get_ports presetn]

# ========= Async Clock Groups =========
set_clock_groups -asynchronous -group {core_clk} -group {apb_clk}

# ========= AXI4-Stream I/O Timing (example margins) =========
# Assume external device launches/captures on core_clk, with modest 200ps margins
set_input_delay  -clock core_clk 0.20 [get_ports {s_axis_tdata[*] s_axis_tkeep[*] s_axis_tvalid s_axis_tlast}]
set_output_delay -clock core_clk 0.20 [get_ports {m_axis_tdata[*] m_axis_tkeep[*] m_axis_tvalid m_axis_tlast s_axis_tready}]
set_input_delay  -clock core_clk 0.20 [get_ports {m_axis_tready}]

# ========= APB I/O Timing =========
set_input_delay  -clock apb_clk  1.00 [get_ports {paddr[*] psel penable pwrite pwdata[*]}]
set_output_delay -clock apb_clk  1.00 [get_ports {prdata[*] pready pslverr}]

# ========= Optional: Drive/Load (tool/flow dependent) =========
# set_drive 2 [get_ports {*}]
# set_load  0.05 [all_outputs]

# ========= Basic DRC Aids =========
# Prevent unrealistic paths through I/O flops if any exist (adjust to design specifics)
# set_false_path -through [get_cells -hier -filter {NAME =~ *io_*}]

# ========= Notes =========
# - Tune I/O delays based on actual board/interface timing.
# - For multi-cycle AES pipelines (future), add set_multicycle_path constraints per stage.
# - If CDC FIFOs are added between core/apb, keep async group split; otherwise add synchronizer exceptions.

