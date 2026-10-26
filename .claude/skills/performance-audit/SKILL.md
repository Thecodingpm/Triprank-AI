---
name: performance-audit
description: Use for Flutter jank, slow screens, rebuild concerns, battery/network complaints, large lists, map/GPS work, image memory, Firestore cost, or complex animation; measure and isolate before rewriting.
---

# Performance Audit

First define the symptom and measure the relevant path. Inspect recent changes, rebuild boundaries, async work, stream/timer lifetimes, and platform constraints.

Check as relevant:

- unnecessary widget/provider rebuilds and large animated subtrees;
- synchronous work on the UI isolate, allocations, parsing, and image decoding/memory;
- list/map rendering, clipping, caching, and viewport behavior;
- GPS/sensor listeners, timers, background work, cancellation, and lifecycle leaks;
- network retries, duplicate calls, Firestore listeners/reads, indexes, and payload size;
- battery impact and 60/120 Hz frame behavior.

Prefer a small measured fix over speculative architecture changes. Add a regression/performance guard when practical, then run targeted tests, analysis, and profiling/device validation when the claim depends on runtime performance.
