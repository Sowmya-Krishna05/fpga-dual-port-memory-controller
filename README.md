# Dual-Port Memory Controller with Collision Arbitration

**Original guided RTL learning project for SoC design / FPGA internships.** The initial design and verification were built and tested with ChatGPT as a guided practice project. They are not the source of an earlier university team project and do not establish the learner's personal experience until the learner studies, reproduces and understands the work. No FPGA board, vendor bitstream, ASIC tape-out, timing closure or measured power/area is claimed.

## 1. Why this design matters

On-chip scratchpads, accelerator buffers, telemetry buffers and memory-mapped SoC subsystems often need two clients to access shared storage. Parallel accesses to different addresses can increase throughput, but two operations involving a write at the same address can have ambiguous hardware semantics. This project defines a deterministic handshaking policy around a **single-clock, synchronous, two-port word memory**.

Use it to practice synthesizable SystemVerilog, memory interfaces, ready/valid flow control, synchronous state, arbitration, scoreboards, test coverage, waveforms and basic synthesis reporting.

## 2. Architecture

```
Port A command                              Port B command
valid/write/addr/wdata                     valid/write/addr/wdata
             |                                          |
             +----------+                   +-----------+
                        v                   v
                 +------------------------------+
                 | Same-address hazard detector |
                 | A priority; B stalls only    |
                 | for a collision with a write |
                 +------------------------------+
                       |                |
                  A accept         B accept
                       |                |
               +-------v----------------v-------+
               |   Dual-port synchronous RAM    |
               |        2^ADDR_WIDTH words       |
               |        DATA_WIDTH bits each    |
               +-------+----------------+-------+
                       |                |
                   A read data      B read data
                   + read valid     + read valid
```

- **Configuration:** defaults to 4 address bits, 16-bit words, giving 16 words / 256 bits. Change `ADDR_WIDTH` and `DATA_WIDTH` to scale the design; use positive integer values. The test runner checks two supported configurations.
- **Clocking:** a common clock; one request per port per cycle. No clock-domain crossing or asynchronous interface.
- **Reset:** synchronous active-high reset resets visible read data and read-valid registers. While reset is asserted, both ready outputs are low and requests are not accepted. Memory contents are not cleared.
- **Storage:** all addresses represent whole words, not byte offsets. No byte enables, burst transfers or outstanding transactions.
- **Read latency:** inputs valid before edge N with ready high are accepted at edge N. For an accepted read, synchronous read data and rvalid become available immediately *after* edge N, and a downstream synchronous consumer can capture them at the next edge. For an accepted write, the memory updates on edge N; there is no write-response port.
- **Read response:** output data holds its last value when there is no accepted read; use rvalid to distinguish fresh data. Neither read port supports response backpressure.
- **Unwritten addresses:** unspecified data until initialized; the testbench explicitly writes every address before reading it.
- **Fairness:** fixed priority is intentionally simple. Repeated same-address A requests can starve B; a future round-robin enhancement could trade off area and latency for fairness.

### Port interface

| Signal | Width | Direction | Meaning |
|---|---:|---|---|
| clk | 1 | input | Common rising-edge clock |
| rst | 1 | input | Synchronous active-high reset |
| a_valid, b_valid | 1 each | input | Request is valid; keep stable if stalled |
| a_write, b_write | 1 each | input | 1 = write, 0 = read |
| a_addr, b_addr | ADDR_WIDTH each | input | Word address |
| a_wdata, b_wdata | DATA_WIDTH each | input | Data to write (ignored on reads) |
| a_ready, b_ready | 1 each | output | Handshake accepts request when valid & ready are high at an edge |
| a_rvalid, b_rvalid | 1 each | output | Accepted read has produced output data |
| a_rdata, b_rdata | DATA_WIDTH each | output | Registered read result |
| b_conflict | 1 | output | Same-address conflict involving a write; B request stalled |

### Collision rules

| Requests at same edge | A accepted? | B accepted? | Result |
|---|---|---|---|
| Different addresses, both valid | Yes | Yes | Independent read/write accesses |
| Same address read/read | Yes | Yes | Both see stored word |
| Same address write/write | Yes | No | A writes; B retains request until ready |
| Same address A read / B write | Yes | No | A reads old word; B writes only after acceptance |
| Same address A write / B read | Yes | No | A writes; B subsequently reads updated word if no additional writes intervene |
| Reset high | No | No | Interface reset; memory remains unchanged |

### Example waveform reasoning

Initially memory[3] = 0x0012. Capture each request on its rising edge.

| Rising edge | Port A request | Port B request | A ready | B ready | Result after edge |
|---|---|---|---:|---:|---|
| N | W addr3 = 0x0034 | R addr3 | 1 | 0 | A commits 0x0034; B rvalid=0 |
| N+1 | Idle | R addr3 (held) | 1 | 1 | B rvalid=1, B rdata=0x0034 |
| N+2 | Idle | Idle | 1 | 1 | B rvalid=0; B rdata retains 0x0034 |

A stalled B producer holds its request fields until an acceptance edge. The controller does not queue rejected commands. There is no externally visible write when B is stalled.

## 3. Run from VS Code / terminal

### Requirements

- Python 3 (only standard-library modules).
- Icarus Verilog (`iverilog` and `vvp`) with SystemVerilog mode support.
- Optional Yosys for synthesis; optional GTKWave for waveform viewing.

Install tools locally using their official distributions, or use WSL Ubuntu if on Windows. Ubuntu example:

```sh
sudo apt update
sudo apt install iverilog yosys gtkwave python3
```

Windows: after installing a Windows-compatible Icarus distribution, add its executable directory to PATH. If using WSL, open the extracted project inside WSL and run the Linux commands. Verify tool visibility using `iverilog -V`; on Windows, PowerShell `Get-Command iverilog,vvp` also helps. The Python launcher may be `py` instead of `python` on Windows.

### Simulate (two configurations)

Open this folder, then use:

```sh
python3 run.py --vcd
```

Windows PowerShell equivalent (if Python is installed as py):

```powershell
py run.py --vcd
```

The script exits nonzero on compile failure, simulator failure, or missing PASS. It generates simulation logs under `build/` and optional VCD waveforms. Try a longer run with `--random-cycles 10000`. The xorshift generator uses a fixed seed for reproducible debugging.

Manual direct run, default configuration:

```sh
iverilog -g2012 -Wall -s tb_dual_port_mem_ctrl -o sim.vvp dual_port_mem_ctrl.sv tb_dual_port_mem_ctrl.sv
vvp sim.vvp +vcd
```

Open GUI waveforms:

```sh
gtkwave build/a4_d16/waveform.vcd
```

Add `clk rst`, A/B valid/write/addr/wdata/ready/rvalid/rdata, and `b_conflict` from the DUT hierarchy. Zoom into the initialization and directed-test portion before the randomized sequence; look for B holding valid and its command while ready is low.

### Generic synthesis

From the project root:

```sh
yosys -s synthesize.ys
```

The script checks hierarchy, converts RTL processes, preserves the generic memory cell initially and reports statistics. Then it intentionally maps that memory into generic logic/flip-flops, performs generic techmap and runs a second sanity check. The generic synthesis netlist is **not a target FPGA or a standard-cell technology implementation**; resource usage cannot be interpreted as LUT count, chip area, timing or power.

For an actual FPGA, pick the device/board first, inspect its memory inference templates, run the vendor synthesis and check its resource report for BRAM mapping. For ASIC, map this controller to standard cells around a compatible memory macro or explicitly accept register-based storage at small depths; use a real technology library and timing constraints for STA/PPA.

## 4. Verified evidence (included in repository)

Actual runs used Icarus Verilog 12.0 and Yosys 0.52. Each configuration ran 1,500 deterministic random cycles plus directed and final memory-audit cycles. All testbench checks passed.

| Coverage/count | 16 x 16 | 8 x 8 |
|---|---:|---:|
| Total checked cycles | 1,549 | 1,533 |
| Accepted A requests | 786 | 771 |
| Accepted B requests | 715 | 701 |
| A reads | 397 | 386 |
| B reads | 362 | 353 |
| B collision stalls | 138 | 146 |
| Same-address read/read | 58 | 51 |
| Same-address write/write | 44 | 43 |
| Same-address A read/B write | 57 | 62 |
| Same-address A write/B read | 37 | 41 |
| Accepted concurrent different-address cycles | 236 | 231 |
| Reset cycles | 2 | 2 |

Total: **3,082 checked clock cycles**. The independent scoreboard checks ready/accept rules and both registered read-data outputs each cycle, including response holds, models accepted writes, checks B stability during backpressure, tests reset and initialization, and audits every word with both ports. The named coverpoint counts are **functional event counts**, not a code/branch coverage percentage or a formal exhaustiveness guarantee.

For the default 16 x 16 synthesis, Yosys reported one generic `$mem_v2` cell before intentionally mapping storage, then 1,631 generic primitive cells (including 256 memory data flip-flops) after mapping. Both structural check passes reported zero problems. No technology mapping, physical timing, FPGA utilization, post-synthesis equivalence or hardware measurement was performed.

`verified_simulation.txt` has actual simulator output.
`yosys_generic.log` contains the actual synthesis log with the local tool installation directory redacted.
`tool_versions.txt` has tool versions.
VCD files are generated locally by `python run.py --vcd`; generated waveforms are excluded from version control.

## 5. Project tree

```
dual_port_mem_ctrl.sv          Synthesizable parameterized RTL
tb_dual_port_mem_ctrl.sv       Scoreboard + directed/random cases
run.py                         Portable compilation and test entry point
synthesize.ys                  Yosys generic synthesis script
verified_simulation.txt        Actual simulator output
yosys_generic.log             Actual generic synthesis log
tool_versions.txt             Tool versions
LEARNING.md                    Exercises and interview preparation
README.md                      Interface, architecture, setup and results
```

## 6. Make this your own work

Follow [LEARNING.md](LEARNING.md) to rerun locally, explain the stall behavior, verify a deliberately injected bug, modify one design/tb feature and save your own results. Record which changes you made and be transparent about assisted work. Do not claim tool, language or board expertise on your résumé until you can demonstrate it yourself. The point is to be able to answer the technical questions, not simply attach source code.
