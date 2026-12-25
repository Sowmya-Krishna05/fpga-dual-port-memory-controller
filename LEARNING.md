# Guided learning and interview practice

## A 3-session learning plan

### Session 1 — simulation and handshake (60–90 minutes)
1. Draw demand/ready/accept arrows without looking at the README.
2. Read the RTL. Identify combinational assignments versus sequential registers.
3. Run the simulation from a freshly extracted folder and save your logs yourself.
4. Open a VCD and explain three cursor positions: B conflict, B retry, B read-valid.
5. Manually predict the read values in the first two write/read boundary tests.

### Session 2 — verification and debugging (90 minutes)
1. Explain the role of the shadow memory in the scoreboard and why simulation must initialize all addresses.
2. In a **copied** design file, intentionally remove `!b_conflict` from B ready. Run the test; locate the first directed failure. Restore correct code and rerun both configurations.
3. Add a new directed test using a nonzero address and a multi-cycle B stall. Keep B valid/address/write/data stable through the stall. Confirm A reads are unchanged until B becomes accepted.
4. Extend the randomized run to 10,000 cycles, inspect the coverage event counters, and state why a longer test is still not proof over all input sequences.

### Session 3 — synthesis and design extension (90 minutes)
1. Run the Yosys script and distinguish the initial generic memory cell from the mapped flip-flop implementation.
2. Explain why clearing every memory address during reset can impede FPGA BRAM inference; consider a valid-bit array if the application needs well-defined unread memory.
3. Possible independent extension: implement round-robin arbitration for repeated conflicting accesses. This changes A ready and B ready; update both ports' handshake behavior, the scoreboard, and fairness-directed tests. Compare stall counts honestly.
4. Record your own tool commands, test results, and design changes. Keep this practice baseline separate from the old team project.

## Technical interview: questions to rehearse

1. **Why do same-address writes need arbitration?** Two ports can try to alter the same word. This design prevents simultaneous conflicting operations so functional behavior is deterministic, independent of undocumented primitive collision behavior.
2. **When is a request accepted?** At the rising edge with valid and ready both high. B must keep a blocked request stable, and the controller must never execute it while blocked.
3. **What is the read latency?** Data and read-valid are registered at the acceptance edge; the consumer samples them at the following edge. A read result isn't defined by rdata alone.
4. **Can two clients read the same word?** Yes, if neither writes that cycle. Concurrent accesses to distinct addresses are allowed.
5. **What if A continuously accesses B's address?** B may starve. An alternative is round-robin conflict arbitration; then A can stall as well.
6. **Why don't we reset the memory array?** The reset handles the interface, not storage. Resetting all locations may prevent a physical memory primitive from being inferred. Clients initialize words before first read or provide valid bits.
7. **How did verification avoid checking only examples?** A separate shadow memory tracks accepted writes; both response channels and their held data are checked each cycle. Directed cases guarantee the corner cases; a fixed-seed random stream expands traffic combinations; the final audit reads every word.
8. **Did the design use actual BRAM or silicon?** Only generic inference and logic mapping were verified. A real FPGA requires board/part selection and vendor resource reports; an ASIC requires a compatible memory macro or logic implementation plus physical/timing flow.
9. **How could this help a pulse-processing project?** A dual-port store can buffer digitized samples or histogram bins between processing blocks. This controller is a small practice building block, not a detector or spectroscopy algorithm.
10. **How would you support dual clock domains?** This design deliberately has one clock. Directly changing one port clock isn't a safe CDC solution; choose a supported dual-clock primitive and implement the appropriate CDC protocol. An asynchronous FIFO with Gray-coded pointers and synchronized pointer crossing is a separate design exercise.

## Evidence to collect before résumé use

- Your own simulator log and screenshot of collision/retry waveform.
- A short, plain-English description of the RTL and one bug you identified and fixed.
- The feature you personally added or changed, tested before/after.
- Your own synthesis report and interpretation with exact target/tool if applicable.
- A link only after you create and review your own repository and accurately state authorship.

**Possible résumé wording only after you have personally reproduced and understood the work:** “Reproduced and extended a parameterized dual-port memory-controller learning design in SystemVerilog using cycle-accurate scoreboard tests and generic Yosys synthesis; validated same-address collision backpressure and retry behavior.” Replace “extended” with the exact feature and only include results you actually verified yourself. This package is an AI-assisted starter; do not describe it as independently authored.
