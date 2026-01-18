# Counterexample Analysis

This document analyzes the actual counterexample traces produced by the TLC model checker (TLC2 Version 2.19) for the intentionally faulty commit specification (`FaultyCommit.tla`) and the permanent coordinator failure specification (`CoordinatorFailure.tla`).

All raw, unmodified TLC outputs are preserved in `results/`.

---

## 1. Summary of All Verification Runs

| Experiment | Specification & Config | Participants | States Generated | Distinct States | Search Depth | Result |
| ---------- | ---------------------- | ------------ | ---------------- | --------------- | ------------ | ------ |
| **1. Correct 2PC (3 nodes)** | `TwoPhaseCommit.tla` / `TwoPhaseCommit.cfg` | `{"n1", "n2", "n3"}` | 98 | 54 | 8 | **PASS** (all safety & liveness properties hold) |
| **2. Correct 2PC (2 nodes)** | `TwoPhaseCommit.tla` / `TwoPhaseCommit2Nodes.cfg` | `{"n1", "n2"}` | 27 | 18 | 6 | **PASS** (all safety & liveness properties hold) |
| **3A. Faulty Commit (`CommitValidity`)** | `FaultyCommit.tla` / `FaultyCommit.cfg` | `{"n1", "n2", "n3"}` | 57 | 29 | 5 | **FAIL** — `CommitValidity` violated at State 5 |
| **3B. Faulty Commit (`Atomicity`)** | `FaultyCommit.tla` / `FaultyCommitAtomicity.cfg` | `{"n1", "n2", "n3"}` | 67 | 39 | 6 | **FAIL** — `Atomicity` violated at State 6 |
| **4. Permanent Coordinator Failure** | `CoordinatorFailure.tla` / `CoordinatorFailure.cfg` | `{"n1", "n2", "n3"}` | 180 | 81 | 8 | **SAFETY PASS / LIVENESS FAIL** — blocked in State 6 (`Stuttering`) |

---

## 2. Safety Counterexamples (`FaultyCommit.tla`)

### The Injected Protocol Defect

In `TwoPhaseCommit.tla`, the coordinator commits only if **every** participant voted `"Yes"` (`\A`):

```tla
if \A p \in Participants : votes[p] = "Yes" then
    coordState := "Commit";
```

In `FaultyCommit.tla`, a single quantifier is changed from universal (`\A`) to existential (`\E`):

```tla
if \E p \in Participants : votes[p] = "Yes" then
    coordState := "Commit";
```

Rejecting participants still unilaterally enter the irreversible `"Aborted"` state (`pc[self] = "Done"`) and never subsequently commit.

### Why Two Separate TLC Configurations Are Used

TLC performs breadth-first search (BFS) and halts as soon as it detects the *first* invariant violation:

- At **State 5**, the coordinator sets `coordState := "Commit"` while `n3` has voted `"No"` (`states["n3"] = "Aborted"`). At this moment, `n1` and `n2` are still `"Prepared"`, so `Atomicity` has not yet been violated, but `CommitValidity` (and `DecisionConsistency`) is violated immediately.
- Therefore, `FaultyCommit.cfg` (checking all safety invariants) stops at State 5 on `CommitValidity`.
- `FaultyCommitAtomicity.cfg` checks only `TypeOK` and `Atomicity`, allowing TLC to explore one transition deeper to **State 6**, where `n1` executes `WaitDecision` and transitions to `"Committed"` while `n3` is `"Aborted"`, exposing the `Atomicity` violation directly.

### Counterexample Trace 3A & 3B (Actual TLC Output from `results/safety-counterexample.txt`)

| Step | Action | `n1` State (Vote) | `n2` State (Vote) | `n3` State (Vote) | Coordinator | Property Status |
| ---- | ------ | ----------------- | ----------------- | ----------------- | ----------- | --------------- |
| 1 | `Init` | `Working` (`None`) | `Working` (`None`) | `Working` (`None`) | `Undecided` | All OK |
| 2 | `Vote("n1")` | `Prepared` (`Yes`) | `Working` (`None`) | `Working` (`None`) | `Undecided` | All OK |
| 3 | `Vote("n2")` | `Prepared` (`Yes`) | `Prepared` (`Yes`) | `Working` (`None`) | `Undecided` | All OK |
| 4 | `Vote("n3")` | `Prepared` (`Yes`) | `Prepared` (`Yes`) | `Aborted` (`No`) | `Undecided` | All OK |
| 5 | `CoordDecide` | `Prepared` (`Yes`) | `Prepared` (`Yes`) | `Aborted` (`No`) | **`Commit`** | **`CommitValidity` VIOLATED** (Run 3A stops here) |
| 6 | `WaitDecision("n1")` | **`Committed`** (`Yes`) | `Prepared` (`Yes`) | **`Aborted`** (`No`) | `Commit` | **`Atomicity` VIOLATED** (Run 3B stops here) |

### Root-Cause Explanation

1. **At State 5 (`CommitValidity` violation):** All three votes are present (`n1 = "Yes"`, `n2 = "Yes"`, `n3 = "No"`). Because the faulty coordinator only requires `\E p : votes[p] = "Yes"`, it issues `coordState = "Commit"` despite `n3` rejecting the transaction. This directly violates **R02** and **R03**.
2. **At State 6 (`Atomicity` violation):** Node `n1` observes `coordState = "Commit"` and commits its local storage changes (`states["n1"] = "Committed"`), while node `n3` has already irreversibly aborted (`states["n3"] = "Aborted"`). The distributed storage system is now in a permanently inconsistent state, violating **R04**.
3. **Fix:** Restoring the universal quantifier (`\A p \in Participants : votes[p] = "Yes"`) eliminates both counterexamples, as confirmed by `results/successful-verification.txt`.

---

## 3. Liveness Counterexample (`CoordinatorFailure.tla`)

### The Blocking Nature of Two-Phase Commit

`CoordinatorFailure.tla` keeps the exact unanimous commit logic of `TwoPhaseCommit.tla`, but adds one crash-stop branch to `CoordStep`:

```tla
or
    \* Permanent crash-stop failure before deciding
    coordAlive := FALSE;
```

### What TLC Verified (Actual Output from `results/liveness-counterexample.txt`)

1. **Exhaustive Safety Verification Passed:** TLC explored the *entire* reachable state space — **180 generated states, 81 distinct states, search depth 8** — with **zero** violations of `TypeOK`, `Atomicity`, `CommitValidity`, `DecisionConsistency`, or `DecisionIrreversibility`. Even when the coordinator crashes permanently, the protocol never causes conflicting outcomes.
2. **Temporal Liveness Verification Failed:** After confirming safety across all 81 distinct states, TLC checked `ParticipantTermination` and `Progress` and generated the following 6-step counterexample ending in infinite stuttering:

| Step | Action | `n1` State (Vote) | `n2` State (Vote) | `n3` State (Vote) | `coordState` | `coordAlive` |
| ---- | ------ | ----------------- | ----------------- | ----------------- | ------------ | ------------ |
| 1 | `Init` | `Working` (`None`) | `Working` (`None`) | `Working` (`None`) | `Undecided` | `TRUE` |
| 2 | `Vote("n3")` | `Working` (`None`) | `Working` (`None`) | `Aborted` (`No`) | `Undecided` | `TRUE` |
| 3 | `Vote("n1")` | `Prepared` (`Yes`) | `Working` (`None`) | `Aborted` (`No`) | `Undecided` | `TRUE` |
| 4 | `CoordStep` (crash) | `Prepared` (`Yes`) | `Working` (`None`) | `Aborted` (`No`) | `Undecided` | **`FALSE`** |
| 5 | `Vote("n2")` | `Prepared` (`Yes`) | `Prepared` (`Yes`) | `Aborted` (`No`) | `Undecided` | `FALSE` |
| 6 | **`Stuttering`** | **`Prepared`** (`Yes`) | **`Prepared`** (`Yes`) | `Aborted` (`No`) | **`Undecided`** | **`FALSE`** |

### Why This Counterexample Matters

- At **State 5**, `n1` and `n2` are waiting at `WaitDecision` (`await coordState \in {"Commit", "Abort"}`), while the coordinator has terminated without deciding (`coordAlive = FALSE`, `coordState = "Undecided"`).
- No further state transition is enabled, so the system stutters forever at **State 6**.
- Both **`Progress`** (`<>(coordState \in {"Commit", "Abort"})`) and **`ParticipantTermination`** (`<>(\A p \in Participants : states[p] \in {"Committed", "Aborted"})`) are violated.
- **Why `n1` and `n2` cannot safely resolve on their own:** From `n1`'s local perspective, it voted `"Yes"` and does not know whether the coordinator crashed before deciding or crashed immediately after telling another node to `"Commit"`. Therefore, in classic 2PC, `Prepared` participants must block until the coordinator recovers — illustrating why Two-Phase Commit is a **blocking protocol**: *safety holds even under coordinator failure, but liveness cannot be guaranteed without recovery or a consensus-backed coordinator (e.g., Paxos/Raft).*

---

## 4. Verification Assumptions

- **Finite model checking:** TLC exhaustively checks all reachable states for the configured participant sets (`N = 2` and `N = 3`).
- **Weak fairness:** Liveness properties in `TwoPhaseCommit.tla` and `CoordinatorFailure.tla` assume weak fairness (`WF_vars`) on every process.
- **`CHECK_DEADLOCK FALSE` in `CoordinatorFailure.cfg`:** Disabled intentionally in Experiment 4 so TLC does not halt early on the blocked state as a generic deadlock, allowing it to verify all safety invariants over all 81 distinct states and produce the exact temporal liveness counterexample.
