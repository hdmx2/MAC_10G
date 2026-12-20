---
name: cocotb-testbench
description: Build self-checking cocotb testbenches for RTL - golden-model methodology, randomized stimulus with backpressure, phase-safe driving, error-event contracts. Use when writing or reviewing a cocotb testbench, verifying a Verilog/SystemVerilog module, or debugging simulation mismatches.
---

# cocotb testbench methodology

Rules distilled from building bit-exact regressions for packet-processing
and DSP cores. Apply all of them; each one exists because its absence
produced a real bug or a false pass.

## Architecture

1. **A golden model is the single source of truth.** Implement the DUT's
   function in plain Python (a separate, importable package - unit-test it
   on its own). The testbench never computes expectations inline; it only
   compares DUT output against the model. If the model and TB share a
   formula, a bug in that formula passes silently.
2. **One broad randomized test + short directed error tests.** The random
   test covers the cross-product of optional features (hundreds of items,
   all fields randomized); each defined error behavior (truncation,
   overflow, protocol violation) gets its own small directed test with
   explicit recovery checks afterwards.
3. **Multi-seed by environment variable.** `SEED_BASE = int(os.environ.get
   ("TB_SEED", "0"))`, offset per test. CI runs at least two seeds.

## Driving and sampling (simulator-race safe)

Use one discipline everywhere: **drive right after RisingEdge; sample at
ReadOnly; call NextTimeStep before the next write.**

- Writing a signal during the ReadOnly phase raises
  `RuntimeError: ...ReadOnly phase` - always `await NextTimeStep()` after
  sampling before driving again.
- A beat is defined as `tvalid && tready` observed in a settled (ReadOnly)
  cycle. Both driver and monitor must use the same definition.
- If a test depends on the exact cycle the DUT samples something (e.g., a
  configuration snapshot), synchronize the stimulus to that edge
  explicitly - present the trigger, await exactly one RisingEdge, then
  start perturbing. Never rely on coroutine scheduling order.

## Stimulus quality

4. **Random idle gaps on every input stream** (`while rng.random() < 0.3:
   idle cycle`). Back-to-back-only stimulus hides handshake bugs.
5. **Random backpressure on every output stream** (toggle `tready` with
   ~70% duty). A testbench that holds `tready=1` cannot catch the most
   common AXI-Stream violation class: outputs mutating during a stall.
6. **Scramble-after-start test for snapshot logic.** If the DUT latches
   configuration/timestamps at a defined instant, corrupt those inputs on
   every cycle after that instant and require outputs to match the
   snapshot. This is the only way to prove multi-word fields cannot tear.

## Monitors

7. **Per-cycle protocol watcher, not per-beat.** Each monitored stream
   asserts every cycle: while `tvalid && !tready`, `tdata`/`tlast` hold
   and `tvalid` stays high.
8. **Define what an error event does to in-flight data.** A cut-through
   DUT may emit partial output before detecting a fault; the monitor must
   implement the documented consumer contract (e.g., drop the unterminated
   group on a truncation event). Grouping output naively by `tlast` merges
   a truncated packet into the next one.

## Interpreting failures

9. **Bit-exact means reproducing the implementation, not the textbook.**
   The golden model must mirror the RTL's actual arithmetic (exact-median
   network vs median-of-medians approximation are different functions) and
   its actual boundary behavior (register freezes after an FSM stops,
   stale ROM samples during startup, saturating counters).
10. **Mismatches clustered at edges are boundary semantics, not noise.**
    A few failing pixels/words at the start or end of a frame mean the
    model's edge assumption is wrong - derive the true behavior from the
    RTL cycle by cycle instead of patching tolerances.

## Windows specifics

11. Use the Python runner (`cocotb_tools.runner.get_runner`) instead of
    Makefiles - GNU make chokes on POSIX paths on Windows. Keep `defines`
    an empty dict (not None) for cross-version compatibility.
12. Clean `sim_build/` when switching between OSes or simulator versions:
    a stale `.vvp` from another Icarus major version fails at runtime.
