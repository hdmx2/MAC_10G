---
name: axi-stream-verification
description: Design and verify AXI-Stream interfaces correctly - handshake stability rules, stable-by-construction output patterns, protocol monitors, backpressure testing. Use when writing RTL with valid/ready handshakes, reviewing AXI-Stream code, or chasing data corruption between streaming blocks.
---

# AXI-Stream correctness

The handshake looks trivial and is the single richest source of silent
data-corruption bugs in streaming designs. These rules come from real
violations found in shipped projects.

## The two contract rules

1. **Master stability:** once `tvalid` is asserted, `tvalid` must stay
   high and `tdata`/`tlast`/`tkeep` must not change until `tready` is
   seen. Violation symptom: words silently lost or duplicated - but only
   when the sink stalls, so it escapes any test that holds `tready=1`.
2. **No combinational valid-from-ready:** `tvalid` must never be derived
   from `tready`. A "sync join" that gates valid with the sinks' readies
   is illegal; downstream IP (e.g., CIC/FIR compiler cores) mis-samples
   under it and produces garbage that looks like a DSP bug, not a
   handshake bug. If one sample must feed two sinks, hold it in a
   register per sink with an independent valid, and reload when both have
   accepted.

## Stable-by-construction design patterns

- **Mux outputs combinationally from state that only advances on
  handshake.** If `tdata` is a function of (FSM state, latched registers)
  and the FSM moves only on `tvalid && tready`, the stability rule cannot
  be violated. This is safer than registered outputs, where the
  data-advance logic must separately check `tready` in every path (the
  classic bug: an output register indexed by a counter that increments on
  a mis-sampled ready).
- **Pass-through coupling** (`m_tvalid = s_tvalid`, `s_tready = m_tready`)
  is legal and zero-latency, but creates a combinational ready path across
  the block; budget for a register slice / skid buffer on long chains or
  high clocks.
- **Latch multi-word fields atomically.** Anything serialized over
  several beats (timestamps, headers) must come from one snapshot taken
  at a defined instant, never sampled live per beat - a live counter
  tears across words.

## Verification requirements

- **Per-cycle stability monitor on every stream, always on.** Portable
  form: a small module with clocked immediate checks (`$error` on
  violation) comparing against the previous cycle's values when
  `tvalid && !tready`. Runs identically under Icarus/Verilator/commercial
  simulators; instantiate under an `ifdef` in sim builds.
- **Randomize `tready` in every test** (~70% duty). The violation class
  literally cannot appear otherwise.
- **Also toggle backpressure across multi-cycle output structures**
  (header sequences, trailers): the highest-risk cycles are transitions
  between FSM phases, where a stalled word gets overwritten by the next
  phase's data.
- Document pulse outputs (single-cycle strobes with no ready): state
  explicitly that a consumer must register them, and what happens to
  in-flight grouped data when an error strobe fires.
