# Distributed Transaction Protocol Verification (Two-Phase Commit)

![TLA+](https://img.shields.io/badge/Formal_Methods-TLA%2B_%2F_PlusCal-blue)
![TLC](https://img.shields.io/badge/Model_Checker-TLC_2.19-brightgreen)
![Protocol](https://img.shields.io/badge/Protocol-Two--Phase_Commit_(2PC)-orange)
![Verification](https://img.shields.io/badge/Verification-Safety_%26_Liveness-purple)

Formal specification, exhaustive state-space model checking, and counterexample analysis of a **Two-Phase Commit (2PC)** distributed transaction protocol using **PlusCal**, **TLA+**, and the **TLC Model Checker**.

This repository demonstrates the complete formal verification lifecycle—from plain-English behavioral requirements (`R01–R06`), to executable PlusCal/TLA+ models, to exhaustive proof of safety and liveness, to automated bug discovery via counterexample traces for both a faulty commit rule and a permanent coordinator crash.

---

## Table of Contents

1. [Problem Statement & Motivation](#1-problem-statement--motivation)
2. [How the Project & Protocol Work](#2-how-the-project--protocol-work)
   - [End-to-End Verification Pipeline](#end-to-end-verification-pipeline)
   - [System Architecture & Execution Flow](#system-architecture--execution-flow)
   - [State Machines](#state-machines)
   - [State Variables, Concurrency & Fairness](#state-variables-concurrency--fairness)
   - [Formal Safety & Liveness Properties](#formal-safety--liveness-properties)
   - [The Four Verification Experiments](#the-four-verification-experiments)
3. [Detailed File & Folder Structure](#3-detailed-file--folder-structure)
   - [Repository Tree](#repository-tree)
   - [Detailed Breakdown of Folders & Files](#detailed-breakdown-of-folders--files)
4. [Behavioral Requirements & Traceability](#4-behavioral-requirements--traceability)
5. [Verification Results & TLA+ Toolbox Screenshots](#5-verification-results--tla-toolbox-screenshots)
6. [Setup & Running the Specifications](#6-setup--running-the-specifications)
7. [References & Acknowledgments](#7-references--acknowledgments)

---

## 1. Problem Statement & Motivation

In distributed storage systems, a single logical transaction frequently spans multiple independent storage nodes. Because each node executes concurrently and can independently reject operations (due to disk failures, lock conflicts, constraint violations, or resource limits), uncoordinated execution risks leaving some nodes **Committed** while others **Aborted**—permanently corrupting cluster-wide data consistency.

Traditional unit and integration tests exercise only a tiny fraction of possible concurrent schedules. In contrast, **formal verification with PlusCal, TLA+, and the TLC Model Checker** mathematically models the protocol and exhaustively explores *every reachable state and concurrent process interleaving* via breadth-first search (BFS). This guarantees design-level safety and liveness bugs are caught before writing production code.

### What This Project Demonstrates

- **Exhaustive Proof of Correctness:** Verifies that a unanimous Two-Phase Commit protocol satisfies all safety and liveness properties across every interleaving for both 2-node and 3-node clusters.
- **Automated Safety Bug Detection:** Shows how a subtle one-character protocol bug (changing universal quantification `\A` to existential `\E`) breaks both `CommitValidity` and `Atomicity`, and how TLC automatically constructs minimal counterexample traces.
- **Formal Proof of Blocking Behavior:** Extends 2PC with a permanent coordinator crash-stop failure to prove that **safety still holds across every reachable state**, while **liveness fails** because `Prepared` participants block indefinitely.

---

## 2. How the Project & Protocol Work

### End-to-End Verification Pipeline

The repository follows a structured, traceable verification workflow:

```mermaid
flowchart LR
    REQ["1. Behavioral Requirements<br/>requirements/behavioral-requirements.md<br/>(R01 - R06)"]
    PCAL["2. PlusCal Algorithm<br/>specs/*.tla<br/>(Concurrent Processes & Fairness)"]
    TLA["3. Official TLA+ Translation<br/>pcal.trans<br/>(Init, Next, Spec, Safety & Liveness)"]
    CFG["4. TLC Model Configs<br/>specs/*.cfg<br/>(Constants, Invariants, Properties)"]
    TLC["5. Exhaustive BFS Checking<br/>TLC Model Checker<br/>(Every Reachable State)"]
    OUT["6. Evidence & Analysis<br/>results/*.txt, Screenshots/,<br/>docs/counterexample-analysis.md"]

    REQ --> PCAL --> TLA --> CFG --> TLC --> OUT
```

1. **Requirements Definition:** Plain-English safety and liveness goals (`R01–R06`) and explicit modeling assumptions are defined first in [`requirements/behavioral-requirements.md`](requirements/behavioral-requirements.md).
2. **Algorithm Modeling (PlusCal):** Concurrent processes (`participant` and `coordinator`) are written in readable PlusCal inside each `.tla` file in [`specs/`](specs/).
3. **TLA+ Translation:** The official `pcal.trans` translator converts each PlusCal block into formal TLA+ state predicates (`Init`, `Next`, `Spec`, `Termination`).
4. **Property Specification:** Domain invariants (`TypeOK`, `Atomicity`, `CommitValidity`, `DecisionConsistency`) and temporal formulas (`DecisionIrreversibility`, `Progress`, `ParticipantTermination`) are appended directly in TLA+.
5. **Model Checking (TLC):** Configuration files (`.cfg`) bind `Participants` (e.g., `{"n1", "n2", "n3"}`) and specify which invariants and temporal properties TLC must check.
6. **Evidence Capture & Analysis:** Raw TLC console outputs are archived in [`results/`](results/), TLA+ Toolbox GUI captures are stored in [`Screenshots/`](Screenshots/), and every counterexample trace is dissected step-by-step in [`docs/counterexample-analysis.md`](docs/counterexample-analysis.md).

---

### System Architecture & Execution Flow

One **Transaction Coordinator** (`"coord"`) coordinates `N` concurrent **Storage Participants** (`Participants = {"n1", "n2", "n3"}` or `{"n1", "n2"}`):

```mermaid
flowchart LR
    C["Coordinator (coord)<br/>Undecided -> Commit | Abort"]
    N1["Storage Node n1<br/>Working -> Prepared | Aborted -> Committed | Aborted"]
    N2["Storage Node n2<br/>Working -> Prepared | Aborted -> Committed | Aborted"]
    N3["Storage Node n3<br/>Working -> Prepared | Aborted -> Committed | Aborted"]

    N1 -- "Phase 1: Vote Yes / No" --> C
    N2 -- "Phase 1: Vote Yes / No" --> C
    N3 -- "Phase 1: Vote Yes / No" --> C
    C -- "Phase 2: Commit / Abort" --> N1
    C -- "Phase 2: Commit / Abort" --> N2
    C -- "Phase 2: Commit / Abort" --> N3
```

The transaction executes in two distinct phases:

1. **Phase 1 — Prepare & Vote (`Vote` action):**
   - Each participant begins in `Working` with vote `"None"`.
   - Independently and concurrently, each participant nondeterministically chooses one of two branches (`either ... or ...`):
     - **Accept (`Yes`):** Records `votes[self] := "Yes"` and moves to `Prepared`. The node enters the *uncertainty window*—it has promised to obey the coordinator and cannot unilaterally commit or abort anymore.
     - **Reject (`No`):** Records `votes[self] := "No"`, unilaterally transitions straight to the terminal `Aborted` state, and finishes (`pc[self] = "Done"`). Because a single `"No"` guarantees the transaction cannot safely commit, rejecting nodes do not wait for Phase 2.
2. **Phase 2 — Global Decision & Application (`CoordDecide` & `WaitDecision` actions):**
   - The coordinator blocks at `await \A p \in Participants : votes[p] /= "None"` until every participant has cast a vote.
   - If **all** participants voted `"Yes"` (`\A p \in Participants : votes[p] = "Yes"`), the coordinator sets `coordState := "Commit"`; otherwise it sets `coordState := "Abort"`.
   - Each `Prepared` participant waiting at `WaitDecision` observes `coordState \in {"Commit", "Abort"}` and transitions into its final irreversible state (`Committed` or `Aborted`).

---

### State Machines

#### Participant State Machine

```mermaid
stateDiagram-v2
    [*] --> Working
    Working --> Prepared : Vote "Yes" (Phase 1)
    Working --> Aborted : Vote "No" (Unilateral Abort)
    Prepared --> Committed : Coordinator = "Commit" (Phase 2)
    Prepared --> Aborted : Coordinator = "Abort" (Phase 2)
    Committed --> [*]
    Aborted --> [*]
```

#### Coordinator State Machine

```mermaid
stateDiagram-v2
    [*] --> Undecided
    Undecided --> Commit : All participants voted "Yes"
    Undecided --> Abort : All voted and at least one voted "No"
    Undecided --> Crashed : Permanent crash (CoordinatorFailure.tla only)
    Commit --> [*]
    Abort --> [*]
    Crashed --> [*]
```

---

### State Variables, Concurrency & Fairness

| Variable | Domain | Initial Value | Role in the Model |
| -------- | ------ | ------------- | ----------------- |
| `states` | `[Participants -> {"Working", "Prepared", "Committed", "Aborted"}]` | All `"Working"` | Local transaction lifecycle state of each storage node. |
| `votes` | `[Participants -> {"None", "Yes", "No"}]` | All `"None"` | Phase 1 vote submitted by each storage node. |
| `coordState` | `{"Undecided", "Commit", "Abort"}` | `"Undecided"` | Global decision issued by the transaction coordinator. |
| `coordAlive` *(failure model only)* | `BOOLEAN` (`TRUE` / `FALSE`) | `TRUE` | Indicates whether the coordinator is still operational or has permanently crashed. |
| `pc` *(generated by PlusCal)* | `[ProcSet -> Labels \cup {"Done"}]` | `"Vote"` / `"CoordDecide"` (or `"CoordStep"`) | Program counter tracking the current control-flow label of every process. |

- **Interleaving Concurrency:** On every step of `Next`, TLC nondeterministically executes one enabled action across all participants and the coordinator, exploring *every possible interleaving* via BFS.
- **Weak Fairness (`fair process`):** All processes are declared `fair`, generating weak fairness (`WF_vars`) in `Spec`. This ensures that any process whose next step remains continuously enabled will eventually be scheduled, preventing trivial infinite-stuttering counterexamples during liveness checking.
- **Disjoint Process IDs:** `ASSUME "coord" \notin Participants` guarantees the coordinator's process identifier never collides with any storage participant.

---

### Formal Safety & Liveness Properties

| Property | Category | Formal Definition | Plain-English Meaning |
| -------- | -------- | ----------------- | --------------------- |
| **`TypeOK`** | Safety Invariant | Domain constraints on `states`, `votes`, `coordState` (and `coordAlive`) | Every variable always holds a valid value in every reachable state. |
| **`Atomicity`** | Safety Invariant (`R04`) | `~(\E p, q \in Participants : states[p] = "Committed" /\ states[q] = "Aborted")` | No two participants ever end up in conflicting final states. |
| **`CommitValidity`** | Safety Invariant (`R02`, `R03`) | `(coordState = "Commit" \/ (\E p \in Participants : states[p] = "Committed")) => (\A p \in Participants : votes[p] = "Yes")` | Neither the coordinator nor any participant can commit unless *every* participant voted `"Yes"`. |
| **`DecisionConsistency`** | Safety Invariant | `(\A p : states[p] = "Committed" => coordState = "Commit") /\ (\A p : states[p] = "Aborted" => coordState /= "Commit")` | Participant outcomes never contradict the coordinator's global decision. |
| **`DecisionIrreversibility`** | Temporal Safety (`R05`) | `[][ ... ]_vars` locking `Committed`, `Aborted`, `Commit`, `Abort` | Once a participant or coordinator reaches a final decision, it can never change in any subsequent state. |
| **`Progress`** | Liveness (`R06`) | `<>(coordState \in {"Commit", "Abort"})` | The coordinator eventually makes a final decision. |
| **`ParticipantTermination`** | Liveness (`R06`) | `<>(\A p \in Participants : states[p] \in {"Committed", "Aborted"})` | Every storage participant eventually reaches `Committed` or `Aborted`. |
| **`Termination`** | Liveness (PlusCal built-in) | `<>(\A self \in ProcSet : pc[self] = "Done")` | Every concurrent process eventually finishes execution. |

---

### The Four Verification Experiments

1. **Experiment 1 & 2 — Correct Two-Phase Commit (`TwoPhaseCommit.tla`):**
   - Verified with **3 nodes** (`TwoPhaseCommit.cfg`) and **2 nodes** (`TwoPhaseCommit2Nodes.cfg`).
   - Exhaustively explores all reachable states and confirms **all safety and liveness properties pass** with zero errors.
2. **Experiment 3A & 3B — Faulty Commit Protocol (`FaultyCommit.tla`):**
   - Injects a single-character bug in the coordinator: `\E p \in Participants : votes[p] = "Yes"` (commits if *at least one* node voted `"Yes"`) instead of `\A` (all nodes).
   - **Why two `.cfg` files exist:** TLC uses BFS and stops on the *first* invariant failure.
     - `FaultyCommit.cfg` checks all invariants and stops at **State 5** when `coordState` becomes `"Commit"` despite `n3` voting `"No"` (`CommitValidity` violated).
     - `FaultyCommitAtomicity.cfg` checks only `TypeOK` and `Atomicity`, allowing TLC to step one transition deeper to **State 6**, where `n1` commits while `n3` is already `"Aborted"` (`Atomicity` violated).
3. **Experiment 4 — Permanent Coordinator Crash (`CoordinatorFailure.tla`):**
   - Keeps the correct unanimous commit logic, but adds a nondeterministic crash-stop branch (`coordAlive := FALSE`) before the coordinator decides.
   - Uses `CHECK_DEADLOCK FALSE` in `CoordinatorFailure.cfg` so TLC does not halt immediately on a generic deadlock, allowing it to exhaustively verify that **all 5 safety properties still pass** across all 81 distinct states before emitting the exact **liveness counterexample** showing `Prepared` nodes (`n1`, `n2`) stuttering forever waiting for the dead coordinator.

---

## 3. Detailed File & Folder Structure

### Repository Tree

```text
Distributed Transaction Protocol Verification/
│
├── README.md                                        # Complete project guide, architecture, usage & results
├── .gitignore                                       # Ignores TLC states/, *.toolbox/, MC.*, and .DS_Store
│
├── specs/                                           # Formal PlusCal/TLA+ specifications & TLC configurations
│   ├── TwoPhaseCommit.tla                           # Correct 2PC PlusCal algorithm, TLA+ translation & properties
│   ├── TwoPhaseCommit.cfg                           # TLC config: 3 participants (all safety + liveness checks)
│   ├── TwoPhaseCommit2Nodes.cfg                     # TLC config: 2 participants (all safety + liveness checks)
│   ├── FaultyCommit.tla                             # Intentionally buggy 2PC (\E instead of \A commit rule)
│   ├── FaultyCommit.cfg                             # TLC config: triggers CommitValidity violation at State 5
│   ├── FaultyCommitAtomicity.cfg                    # TLC config: isolates Atomicity violation at State 6
│   ├── CoordinatorFailure.tla                       # 2PC extended with permanent coordinator crash-stop failure
│   └── CoordinatorFailure.cfg                       # TLC config: verifies safety passes while liveness fails
│
├── requirements/                                    # Pre-formalization requirements engineering
│   └── behavioral-requirements.md                   # Plain-English requirements (R01–R06), scope & traceability
│
├── docs/                                            # In-depth technical design & trace documentation
│   ├── protocol-design.md                           # Architecture, state machines, variables, fairness & formulas
│   └── counterexample-analysis.md                   # Step-by-step root-cause analysis of TLC counterexamples
│
├── results/                                         # Unmodified raw TLC2 (v2.19) verification logs
│   ├── successful-verification.txt                  # Passing TLC logs for 3-node and 2-node TwoPhaseCommit
│   ├── safety-counterexample.txt                    # Failing TLC traces for CommitValidity & Atomicity bugs
│   └── liveness-counterexample.txt                  # Failing TLC liveness trace for permanent coordinator crash
│
└── Screenshots/                                     # TLA+ Toolbox GUI screenshots of model checking runs
    ├── Screenshot 2026-12-03 at 1.09.10 PM.png      # TLA+ Toolbox: TwoPhaseCommit passing (54 distinct states)
    ├── Screenshot 2026-12-03 at 4.36.13 PM.png      # TLA+ Toolbox: FaultyCommit invariant violation detected
    └── Screenshot 2026-12-03 at 5.41.51 PM.png      # TLA+ Toolbox: CoordinatorFailure temporal liveness violation
```

---

### Detailed Breakdown of Folders & Files

#### Root Files

| File | Description |
| ---- | ----------- |
| [`README.md`](README.md) | Primary documentation explaining the problem, protocol mechanics, architecture diagrams, folder/file breakdown, verification results, screenshots, and reproduction commands. |
| [`.gitignore`](.gitignore) | Prevents generated TLC state dumps (`states/`), TLA+ Toolbox workspace folders (`*.toolbox/`), temporary model files (`MC.tla`, `MC.cfg`, `MC_TE.*`), backup files (`*.old`), and macOS `.DS_Store` files from being committed to Git. |

#### `specs/` — Formal Specifications & TLC Configurations

Contains all three PlusCal/TLA+ modules (each embedding both the human-readable PlusCal algorithm and its verified `pcal.trans` TLA+ translation) alongside five TLC `.cfg` files that drive every verification experiment.

| File | Purpose & What It Checks | Constants / Settings | Expected Outcome |
| ---- | ------------------------ | -------------------- | ---------------- |
| [`specs/TwoPhaseCommit.tla`](specs/TwoPhaseCommit.tla) | Core, correct Two-Phase Commit specification with `fair process` participants and coordinator, plus all 5 safety properties and 3 liveness properties. | — | Source module |
| [`specs/TwoPhaseCommit.cfg`](specs/TwoPhaseCommit.cfg) | Runs full safety (`TypeOK`, `Atomicity`, `CommitValidity`, `DecisionConsistency`, `DecisionIrreversibility`) and liveness (`Progress`, `ParticipantTermination`, `Termination`) checks. | `Participants = {"n1", "n2", "n3"}` | **PASS** (98 states / 54 distinct) |
| [`specs/TwoPhaseCommit2Nodes.cfg`](specs/TwoPhaseCommit2Nodes.cfg) | Same full safety and liveness suite as above, scaled to a 2-node cluster for quick inspection and state-space comparison. | `Participants = {"n1", "n2"}` | **PASS** (27 states / 18 distinct) |
| [`specs/FaultyCommit.tla`](specs/FaultyCommit.tla) | Deliberately defective 2PC where the coordinator commits on `\E p : votes[p] = "Yes"` instead of unanimous `\A`, demonstrating automated bug detection. | — | Source module |
| [`specs/FaultyCommit.cfg`](specs/FaultyCommit.cfg) | Checks all safety invariants (`TypeOK`, `CommitValidity`, `Atomicity`, `DecisionConsistency`) against `FaultyCommit.tla`. | `Participants = {"n1", "n2", "n3"}` | **FAIL** — `CommitValidity` violated at State 5 |
| [`specs/FaultyCommitAtomicity.cfg`](specs/FaultyCommitAtomicity.cfg) | Checks only `TypeOK` and `Atomicity` so TLC proceeds past State 5 to expose conflicting `Committed` vs. `Aborted` participants. | `Participants = {"n1", "n2", "n3"}` | **FAIL** — `Atomicity` violated at State 6 |
| [`specs/CoordinatorFailure.tla`](specs/CoordinatorFailure.tla) | Extends correct 2PC with `coordAlive` and a nondeterministic permanent crash-stop transition in `CoordStep`. | — | Source module |
| [`specs/CoordinatorFailure.cfg`](specs/CoordinatorFailure.cfg) | Checks all 5 safety properties + `ParticipantTermination` and `Progress` with deadlock detection disabled (`CHECK_DEADLOCK FALSE`) so temporal checking runs on blocked stuttering states. | `Participants = {"n1", "n2", "n3"}`, `CHECK_DEADLOCK FALSE` | **SAFETY PASS / LIVENESS FAIL** (81 distinct states; blocked at State 6) |

#### `requirements/` — Behavioral Requirements

| File | Description |
| ---- | ----------- |
| [`requirements/behavioral-requirements.md`](requirements/behavioral-requirements.md) | Defines the plain-English functional, safety, and liveness requirements (**R01–R06**), states the explicit modeling scope and assumptions (single transaction, reliable shared state, weak fairness, crash-stop scope), and provides a full requirements-to-TLA+ traceability matrix. |

#### `docs/` — Design & Counterexample Analysis

| File | Description |
| ---- | ----------- |
| [`docs/protocol-design.md`](docs/protocol-design.md) | Deep-dive engineering documentation covering system architecture, participant/coordinator state machines, the Phase 1 unilateral abort and `Prepared` uncertainty window, state variable domains, PlusCal weak-fairness semantics, exact TLA+ property definitions, and modeling trade-offs. |
| [`docs/counterexample-analysis.md`](docs/counterexample-analysis.md) | State-by-state tables and root-cause analysis of every generated TLC counterexample: explains why `FaultyCommit` needs two `.cfg` files, traces States 1–6 for `CommitValidity` and `Atomicity`, and explains why `CoordinatorFailure` proves 2PC is a *blocking protocol*. |

#### `results/` — Raw TLC Verification Logs

Contains unmodified output captured directly from **TLC2 Version 2.19** so anyone can audit the exact commands, state counts, fingerprints, and error traces without re-running Java.

| File | Contents |
| ---- | -------- |
| [`results/successful-verification.txt`](results/successful-verification.txt) | Complete passing TLC output for **Experiment 1** (3 nodes: 98 states generated, 54 distinct, depth 8) and **Experiment 2** (2 nodes: 27 states generated, 18 distinct, depth 6). |
| [`results/safety-counterexample.txt`](results/safety-counterexample.txt) | Full failing TLC traces for **Experiment 3A** (`CommitValidity` violated at State 5) and **Experiment 3B** (`Atomicity` violated at State 6: `n1 = "Committed"`, `n3 = "Aborted"`). |
| [`results/liveness-counterexample.txt`](results/liveness-counterexample.txt) | Full TLC output for **Experiment 4** proving zero safety violations across all 180 generated / 81 distinct states, followed by the 6-state temporal liveness counterexample ending in `Stuttering` with `coordAlive = FALSE` and `n1, n2 = "Prepared"`. |

#### `Screenshots/` — TLA+ Toolbox GUI Captures

Visual verification evidence captured from the **TLA+ Toolbox** desktop IDE showing live model-checking statistics, action coverage tables, and error traces:

| File | What It Captures |
| ---- | ---------------- |
| `Screenshots/Screenshot 2026-12-03 at 1.09.10 PM.png` | **Correct 2PC (`TwoPhaseCommit`):** Green parsed spec, diameter 8, 98 states found, 54 distinct states, 0 errors, and per-action coverage (`Init`, `Vote`, `CoordDecide`, `WaitDecision`, `Terminating`). |
| `Screenshots/Screenshot 2026-12-03 at 4.36.13 PM.png` | **Faulty Commit (`FaultyCommit`):** TLC halts early (`State space exploration incomplete`, 1 Error, queue size 4) upon hitting the safety invariant violation. |
| `Screenshots/Screenshot 2026-12-03 at 5.41.51 PM.png` | **Coordinator Failure (`CoordinatorFailure`):** All 180 states / 81 distinct states explored with zero safety errors, followed by the TLC Errors pane displaying `Temporal properties were violated` and the interactive Error-Trace highlighting `coordAlive = FALSE` with `coordState = "Undecided"`. |

---

## 4. Behavioral Requirements & Traceability

Full requirement specifications and assumptions are documented in [`requirements/behavioral-requirements.md`](requirements/behavioral-requirements.md).

| ID | Behavioral Requirement | Formal TLA+ / PlusCal Artifact | Property Kind |
| -- | ---------------------- | ------------------------------ | ------------- |
| **R01** | Every participant can independently accept or reject a transaction. | `Vote` nondeterministic `either ... or ...` branch + `TypeOK` | Concurrency / Type Safety |
| **R02** | The coordinator commits only if **all** participants accept. | `CommitValidity` | Safety Invariant |
| **R03** | If **any** participant rejects, the transaction must abort. | Coordinator `if \A p : votes[p] = "Yes"` + `CommitValidity` + `DecisionConsistency` + `Progress` | Safety & Liveness |
| **R04** | No two participants can reach conflicting final decisions. | `Atomicity` | Safety Invariant |
| **R05** | A final transaction decision cannot be reversed. | `DecisionIrreversibility` (`[][...]_vars`) | Temporal Safety |
| **R06** | Under normal operating conditions and fair scheduling, every transaction eventually completes. | `Progress`, `ParticipantTermination`, and PlusCal's `Termination` under `WF_vars` | Liveness |

---

## 5. Verification Results & TLA+ Toolbox Screenshots

All results below were produced by running **TLC2 Version 2.19** against the specifications in [`specs/`](specs/).

| Experiment | Config | States Generated | Distinct States | Search Depth | Outcome | Raw Log |
| ---------- | ------ | ---------------- | --------------- | ------------ | ------- | ------- |
| **1. Correct 2PC (3 nodes)** | `TwoPhaseCommit.cfg` | 98 | 54 | 8 | **PASS** — All safety & liveness properties hold | [successful-verification.txt](results/successful-verification.txt) |
| **2. Correct 2PC (2 nodes)** | `TwoPhaseCommit2Nodes.cfg` | 27 | 18 | 6 | **PASS** — All safety & liveness properties hold | [successful-verification.txt](results/successful-verification.txt) |
| **3A. Faulty Commit (`CommitValidity`)** | `FaultyCommit.cfg` | 57 | 29 | 5 | **FAIL** — `CommitValidity` violated at State 5 | [safety-counterexample.txt](results/safety-counterexample.txt) |
| **3B. Faulty Commit (`Atomicity`)** | `FaultyCommitAtomicity.cfg` | 67 | 39 | 6 | **FAIL** — `Atomicity` violated at State 6 | [safety-counterexample.txt](results/safety-counterexample.txt) |
| **4. Permanent Coordinator Failure** | `CoordinatorFailure.cfg` | 180 | 81 | 8 | **SAFETY PASS / LIVENESS FAIL** — `Prepared` nodes block at State 6 (`Stuttering`) | [liveness-counterexample.txt](results/liveness-counterexample.txt) |

### TLA+ Toolbox Visual Results

#### 1. Correct Two-Phase Commit — Exhaustive Verification Passed (54 Distinct States, 0 Errors)
![TwoPhaseCommit Model Checking Passed](Screenshots/Screenshot%202026-12-03%20at%201.09.10%E2%80%AFPM.png)

#### 2. Faulty Commit — Safety Violation Detected Automatically by TLC
![FaultyCommit Safety Violation](Screenshots/Screenshot%202026-12-03%20at%204.36.13%E2%80%AFPM.png)

#### 3. Permanent Coordinator Failure — Safety Verified Across 81 Distinct States, Liveness Violated
![CoordinatorFailure Temporal Liveness Violation](Screenshots/Screenshot%202026-12-03%20at%205.41.51%E2%80%AFPM.png)

### Key Takeaways

- **Exhaustive Concurrency Proof:** Across all 54 distinct states (3 nodes) and 18 distinct states (2 nodes), the correct Two-Phase Commit model satisfies every safety and liveness requirement (`R01–R06`).
- **Precision Bug Localization:** Weakening the commit rule from `\A` to `\E` immediately yields a minimal 5-step trace breaking `CommitValidity` and a 6-step trace breaking `Atomicity` (`n1 = "Committed"` while `n3 = "Aborted"`).
- **Formal Blocking Proof:** Permanent coordinator failure never violates `Atomicity`, `CommitValidity`, `DecisionConsistency`, or `DecisionIrreversibility`, yet breaks `Progress` and `ParticipantTermination`—formally demonstrating why classic 2PC is a *blocking protocol* that requires recovery or consensus-backed coordination (e.g., Paxos/Raft) for high availability.

---

## 6. Setup & Running the Specifications

### Prerequisites

- **Java 11+** (`java -version`)
- Either:
  - **[TLA+ Toolbox](https://lamport.azurewebsites.net/tla/toolbox.html)** (desktop IDE) or the **VS Code TLA+ extension**, **or**
  - **[`tla2tools.jar`](https://github.com/tlaplus/tlaplus/releases/latest)** for running PlusCal translation and TLC from the command line.

### Option A: TLA+ Toolbox (GUI)

1. Open any `.tla` file in [`specs/`](specs/) via **File → Open Spec → Add New Spec**.
2. *(Optional)* Re-translate the PlusCal block into TLA+ using **File → Translate PlusCal Algorithm** (`Cmd+T` on macOS / `Ctrl+T` on Windows/Linux).
3. Create a new Model (**TLC Model Checker → New Model**):
   - Assign `Participants <- {"n1", "n2", "n3"}` (or `{"n1", "n2"}`) as an ordinary assignment.
   - Add the **Invariants** and **Properties** listed in the matching `.cfg` file under `specs/`.
   - For `CoordinatorFailure.tla`, **uncheck Deadlock** in the Model Overview (matching `CHECK_DEADLOCK FALSE`) so TLC finishes safety verification across all 81 states and reports the temporal liveness counterexample.
4. Click **Run TLC** to reproduce the verification results and inspect any error trace interactively.

### Option B: Command Line (`tla2tools.jar`)

1. Download [`tla2tools.jar`](https://github.com/tlaplus/tlaplus/releases/latest) into the project root (or reference its path).
2. *(Optional)* Re-run the official PlusCal translator (passing `-nocfg` preserves the repository's `.cfg` files):
   ```bash
   java -cp tla2tools.jar pcal.trans -nocfg specs/TwoPhaseCommit.tla
   ```
3. Run all five TLC verification experiments:
   ```bash
   # Experiment 1: Correct Two-Phase Commit (3 participants) — PASS
   java -XX:+UseParallelGC -cp tla2tools.jar tlc2.TLC -workers 1 \
     -config specs/TwoPhaseCommit.cfg specs/TwoPhaseCommit.tla

   # Experiment 2: Correct Two-Phase Commit (2 participants) — PASS
   java -XX:+UseParallelGC -cp tla2tools.jar tlc2.TLC -workers 1 \
     -config specs/TwoPhaseCommit2Nodes.cfg specs/TwoPhaseCommit.tla

   # Experiment 3A: Faulty Commit — CommitValidity counterexample — FAIL (expected)
   java -XX:+UseParallelGC -cp tla2tools.jar tlc2.TLC -workers 1 \
     -config specs/FaultyCommit.cfg specs/FaultyCommit.tla

   # Experiment 3B: Faulty Commit — Atomicity counterexample — FAIL (expected)
   java -XX:+UseParallelGC -cp tla2tools.jar tlc2.TLC -workers 1 \
     -config specs/FaultyCommitAtomicity.cfg specs/FaultyCommit.tla

   # Experiment 4: Permanent Coordinator Failure — Safety PASS, Liveness FAIL (expected)
   java -XX:+UseParallelGC -cp tla2tools.jar tlc2.TLC -workers 1 \
     -config specs/CoordinatorFailure.cfg specs/CoordinatorFailure.tla
   ```

---

## 7. References & Acknowledgments

- Jim Gray, *"Notes on Data Base Operating Systems,"* Operating Systems: An Advanced Course, Lecture Notes in Computer Science, Vol. 60, Springer, 1978.
- Leslie Lamport, *Specifying Systems: The TLA+ Language and Tools for Hardware and Software Engineers*, Addison-Wesley, 2002.
- Leslie Lamport, *A PlusCal User's Manual (C-Syntax)*, TLA+ Project Documentation.
- All PlusCal and TLA+ specifications in this repository are original educational implementations created for formal verification study.
