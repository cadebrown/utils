---
name: scientific-simulation
description: Design and test numerical simulations, stochastic experiments and parameter sweeps. Use for model assumptions, convergence, sensitivities and reproducible results. Use interactive-systems for game movement and rendering behavior.
---

# Distinguish model error from numerical error

Define the quantities and units, operating range, initial and boundary conditions, time scale, update rule and intended inference. Write down a prediction that can falsify the implementation. Start with a small case where one result is available independently. Estimate memory, run time and output size before launching a sweep.

1. Pin software and record precision, backend, inputs, random generator, seed stream and output schema. Keep input and result directories separate. For durable local tooling prefer a reusable Rust model and a small driver. Use Python for one-off numerical analysis, plotting and checks.
2. Test zero input, symmetry or a conserved quantity. For a simple constant-acceleration model compare position against `x₀ + v₀t + at²/2` at a shared physical time. Check the sign convention and units before fitting any free parameter.
3. Compare step sizes `h`, `h/2` and `h/4` at matching observation times. Track error in the requested quantity. A stable value can remain biased. For stochastic output use independent replications, report dispersion and document paired random streams if comparing two methods.
4. Estimate sensitivity to each uncertain parameter. Separate truncation error, sampling uncertainty and model assumptions. Verify checkpoints with an interrupted short run before relying on them. Scale up only after the small case, resource estimate and convergence check are credible.

Deliver a reproducible command, short data dictionary, source and result summaries. Mark simulated values, ranges and out-of-domain cases. An animation should follow the computed state and its actual time base.
