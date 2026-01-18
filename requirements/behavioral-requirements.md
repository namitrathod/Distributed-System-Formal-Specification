# Behavioral Requirements: Distributed Transaction Protocol (Two-Phase Commit)

## 1. Purpose and System Context

In a distributed storage system, a single logical transaction often must update data across multiple independent storage nodes. Because storage nodes operate concurrently and can fail or reject writes independently (for example, due to disk errors, lock conflicts, or insufficient space), the system requires a coordination protocol to keep all participating nodes consistent.

This document specifies the plain-English behavioral requirements for a simplified **Two-Phase Commit (2PC)** distributed transaction protocol consisting of:

- **One Transaction Coordinator** managing the global decision (`Undecided`, `Commit`, or `Abort`).
- **Multiple Concurrent Storage Participants** (`Participants`, verified with 2 and 3 nodes) that independently process the transaction (`Working`, `Prepared`, `Committed`, or `Aborted`).

These requirements are defined *before* formal specification and serve as the source of truth for the PlusCal algorithms, TLA+ safety invariants, and temporal liveness properties in `specs/`.

---

## 2. Behavioral Requirements

| ID  | Category | Behavioral Requirement |
| --- | -------- | ---------------------- |
| **R01** | Functional / Concurrency | Every participant can independently accept (vote `Yes` and enter `Prepared`) or reject (vote `No` and enter `Aborted`) a transaction. |
| **R02** | Safety (Validity) | The coordinator commits only if **all** participants accept the transaction. |
| **R03** | Safety & Liveness (Abort) | If **any** participant rejects the transaction, the transaction must abort. |
| **R04** | Safety (Atomicity) | No two participants can reach conflicting final decisions (one `Committed` while another is `Aborted`). |
| **R05** | Safety (Irreversibility) | A final transaction decision (`Committed` or `Aborted` for participants; `Commit` or `Abort` for the coordinator) cannot be reversed. |
| **R06** | Liveness (Completion) | Under normal operating conditions and fair scheduling, every transaction eventually completes (the coordinator decides and every participant reaches `Committed` or `Aborted`). |

---

## 3. Modeling Scope and Explicit Assumptions

To keep the formal model focused, reviewable, and faithful to classic Two-Phase Commit theory:

1. **Single Transaction Instance:** The specification models one distributed transaction executing across `Participants`.
2. **Asynchronous Interleaving Concurrency:** Processes take atomic steps in arbitrary interleavings explored exhaustively by TLC.
3. **Reliable Communication (Base Model):** Votes and coordinator decisions are shared through atomic state visibility without message corruption or reordering.
4. **Fair Scheduling (Liveness Assumption):** Both the coordinator and all participants have **weak fairness** (`WF`) on their enabled actions in `TwoPhaseCommit.tla`. Without fairness, a scheduler could indefinitely starve a process and prevent termination.
5. **Failure Model Scope:**
   - `TwoPhaseCommit.tla` assumes no permanent node or coordinator crashes (normal operating conditions required by **R06**).
   - `CoordinatorFailure.tla` explicitly relaxes this assumption by introducing a permanent crash-stop failure of the coordinator before deciding, demonstrating that **R02–R05** (safety) continue to hold while **R06** (liveness) fails.

---

## 4. Requirements-to-Properties Traceability

| Req ID | Formalization in TLA+ / PlusCal | Property Type | Verified In |
| ------ | ------------------------------- | ------------- | ----------- |
| **R01** | Nondeterministic `either ... or ...` voting choice in `participant` process (`Working -> Prepared` with `"Yes"`, or `Working -> Aborted` with `"No"`) | Algorithm behavior + `TypeOK` | `TwoPhaseCommit.tla` |
| **R02** | `CommitValidity`: coordinator deciding `"Commit"` or any participant reaching `"Committed"` implies `\A p \in Participants : votes[p] = "Yes"` | Safety Invariant | `TwoPhaseCommit.tla` (PASS), `FaultyCommit.tla` (FAIL) |
| **R03** | Enforced by coordinator decision logic (`if \A p : votes[p] = "Yes" ... else coordState := "Abort"`), `CommitValidity`, `DecisionConsistency`, `Progress`, and `Termination` | Safety + Liveness | `TwoPhaseCommit.tla` (PASS), `FaultyCommit.tla` (FAIL) |
| **R04** | `Atomicity`: `~(\E p, q \in Participants : states[p] = "Committed" /\ states[q] = "Aborted")` | Safety Invariant | `TwoPhaseCommit.tla` (PASS), `FaultyCommit.tla` (FAIL), `CoordinatorFailure.tla` (PASS) |
| **R05** | `DecisionIrreversibility`: action property `[][... ]_vars` asserting `Committed`, `Aborted`, `Commit`, and `Abort` never change in subsequent steps; enforced by terminal process control flow | Temporal Safety Property | `TwoPhaseCommit.tla` (PASS), `CoordinatorFailure.tla` (PASS) |
| **R06** | `Progress`: `<>(coordState \in {"Commit", "Abort"})`, `ParticipantTermination`: `<>(\A p \in Participants : states[p] \in {"Committed", "Aborted"})`, and PlusCal's `Termination` under weak fairness | Liveness Properties | `TwoPhaseCommit.tla` (PASS), `CoordinatorFailure.tla` (FAIL) |
