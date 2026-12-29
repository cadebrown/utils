---
name: domain-modeling
description: Resolve overloaded names, ambiguous data models and state transitions in APIs, diagrams or code. Use for vocabulary and identity questions or a proposed domain redesign. A spelling edit alone needs no modeling pass.
---

# Test the distinction with a case the design must represent

Start with two real operations and the records they produce. Read the closest specification, public types, storage schema, tests and any project glossary. Trace the same object through both operations. Record conflicting uses with their locations before proposing new terminology.

## Check identity and lifetime

Ask which things can change independently, which can exist without the other, and what remains the same across a retry. Draw the smallest useful relationship or transition table. Mark illegal transitions and missing states. Separate facts recorded at an instant from mutable state and derived views. Use the vocabulary already established by the owning component when it expresses the distinction.

For example, a delivery system calls both a customer's instruction and a carrier visit a “delivery.” A failed visit followed by a successful one needs one shipment and two attempts.

| Event | Shipment | Attempt |
| --- | --- | --- |
| Book pickup | S4 is pending | None |
| Driver cannot enter | S4 is pending | A1 failed |
| Driver collects parcel | S4 is collected | A2 succeeded |

The shipment ID answers “which shipment?” The attempt ID answers “which visit?” Counting distinct shipments with failures loses repeated failures on one shipment. Test the boundary with a pending shipment that has never had a visit and a duplicate notification for A1. If the specification permits multiple parcels per shipment, keep parcel identity separate.

## Limit the change to its audience

In a design review, return the distinction, a concrete counterexample and the one remaining policy question, if any. Label newly proposed names. Keep external field names and quotations exact. A clearer label in a diagram can resolve confusion without a data migration.

For an authorized rename, enumerate callers, serialized keys, stored values, reports and generated clients. Agree on the compatibility period and behavior when both spellings arrive. Test old input, new input and the rejected ambiguous case. Update the owning documentation and diagrams together. Leave migration or publication outside a naming-only request.
