--------------------------- MODULE TwoPhaseCommit ---------------------------
(***************************************************************************)
(* Formal Specification of a Simplified Two-Phase Commit (2PC) Protocol    *)
(*                                                                         *)
(* Models one transaction coordinator and multiple concurrent storage      *)
(* participants executing a single distributed transaction:                *)
(*   - Phase 1 (Prepare & Vote): Each participant independently votes      *)
(*     "Yes" (entering "Prepared") or "No" (unilaterally entering          *)
(*     "Aborted").                                                         *)
(*   - Phase 2 (Decision): Once all votes arrive, the coordinator decides  *)
(*     "Commit" iff every participant voted "Yes"; otherwise it decides    *)
(*     "Abort". Prepared participants then apply the coordinator's final   *)
(*     decision ("Committed" or "Aborted").                                *)
(*                                                                         *)
(* Educational original specification inspired by standard Two-Phase       *)
(* Commit literature (Gray, 1978; Lamport, "Specifying Systems").          *)
(***************************************************************************)

CONSTANT Participants

ASSUME Participants /= {}
ASSUME "coord" \notin Participants

(* --algorithm TwoPhaseCommit

variables
    \* Each storage participant starts in "Working"
    states = [p \in Participants |-> "Working"],
    \* Vote recorded for each participant: "None", "Yes", or "No"
    votes = [p \in Participants |-> "None"],
    \* Global coordinator decision: "Undecided", "Commit", or "Abort"
    coordState = "Undecided";

\* Concurrent storage participant processes (weakly fair)
fair process participant \in Participants
begin
    Vote:
        either
            \* Accept transaction (Phase 1: Prepare)
            states[self] := "Prepared";
            votes[self] := "Yes";
            WaitDecision:
                \* Phase 2: Wait for coordinator decision and apply it
                await coordState \in {"Commit", "Abort"};
                if coordState = "Commit" then
                    states[self] := "Committed";
                else
                    states[self] := "Aborted";
                end if;
        or
            \* Reject transaction (Phase 1: Unilateral Abort)
            states[self] := "Aborted";
            votes[self] := "No";
        end either;
end process;

\* Single transaction coordinator process (weakly fair)
fair process coordinator = "coord"
begin
    CoordDecide:
        \* Wait until all participants have voted
        await \A p \in Participants : votes[p] /= "None";
        \* Commit only on unanimous Yes votes; otherwise Abort
        if \A p \in Participants : votes[p] = "Yes" then
            coordState := "Commit";
        else
            coordState := "Abort";
        end if;
end process;

end algorithm; *)
\* BEGIN TRANSLATION (chksum(pcal) = "a650ffb5" /\ chksum(tla) = "33c9881a")
VARIABLES states, votes, coordState, pc

vars == << states, votes, coordState, pc >>

ProcSet == (Participants) \cup {"coord"}

Init == (* Global variables *)
        /\ states = [p \in Participants |-> "Working"]
        /\ votes = [p \in Participants |-> "None"]
        /\ coordState = "Undecided"
        /\ pc = [self \in ProcSet |-> CASE self \in Participants -> "Vote"
                                        [] self = "coord" -> "CoordDecide"]

Vote(self) == /\ pc[self] = "Vote"
              /\ \/ /\ states' = [states EXCEPT ![self] = "Prepared"]
                    /\ votes' = [votes EXCEPT ![self] = "Yes"]
                    /\ pc' = [pc EXCEPT ![self] = "WaitDecision"]
                 \/ /\ states' = [states EXCEPT ![self] = "Aborted"]
                    /\ votes' = [votes EXCEPT ![self] = "No"]
                    /\ pc' = [pc EXCEPT ![self] = "Done"]
              /\ UNCHANGED coordState

WaitDecision(self) == /\ pc[self] = "WaitDecision"
                      /\ coordState \in {"Commit", "Abort"}
                      /\ IF coordState = "Commit"
                            THEN /\ states' = [states EXCEPT ![self] = "Committed"]
                            ELSE /\ states' = [states EXCEPT ![self] = "Aborted"]
                      /\ pc' = [pc EXCEPT ![self] = "Done"]
                      /\ UNCHANGED << votes, coordState >>

participant(self) == Vote(self) \/ WaitDecision(self)

CoordDecide == /\ pc["coord"] = "CoordDecide"
               /\ \A p \in Participants : votes[p] /= "None"
               /\ IF \A p \in Participants : votes[p] = "Yes"
                     THEN /\ coordState' = "Commit"
                     ELSE /\ coordState' = "Abort"
               /\ pc' = [pc EXCEPT !["coord"] = "Done"]
               /\ UNCHANGED << states, votes >>

coordinator == CoordDecide

(* Allow infinite stuttering to prevent deadlock on termination. *)
Terminating == /\ \A self \in ProcSet: pc[self] = "Done"
               /\ UNCHANGED vars

Next == coordinator
           \/ (\E self \in Participants: participant(self))
           \/ Terminating

Spec == /\ Init /\ [][Next]_vars
        /\ \A self \in Participants : WF_vars(participant(self))
        /\ WF_vars(coordinator)

Termination == <>(\A self \in ProcSet: pc[self] = "Done")

\* END TRANSLATION 

(***************************************************************************)
(* Safety Properties (Invariants & Action Properties)                      *)
(***************************************************************************)

\* All state variables stay within their permitted domains.
TypeOK ==
    /\ states \in [Participants -> {"Working", "Prepared", "Committed", "Aborted"}]
    /\ votes \in [Participants -> {"None", "Yes", "No"}]
    /\ coordState \in {"Undecided", "Commit", "Abort"}

\* R04: No two participants can reach conflicting final decisions.
Atomicity ==
    ~(\E p, q \in Participants :
        states[p] = "Committed" /\
        states[q] = "Aborted")

\* R02 & R03: A commit decision requires unanimous Yes votes.
CommitValidity ==
    (coordState = "Commit" \/ (\E p \in Participants : states[p] = "Committed"))
        => (\A p \in Participants : votes[p] = "Yes")

\* Participants never contradict the coordinator's final decision.
DecisionConsistency ==
    /\ (\A p \in Participants : states[p] = "Committed" => coordState = "Commit")
    /\ (\A p \in Participants : states[p] = "Aborted" => coordState /= "Commit")

\* R05: Final decisions ("Committed", "Aborted", "Commit", "Abort") are irreversible.
DecisionIrreversibility ==
    [][ /\ (\A p \in Participants :
                states[p] = "Committed" => states'[p] = "Committed")
        /\ (\A p \in Participants :
                states[p] = "Aborted" => states'[p] = "Aborted")
        /\ (coordState = "Commit" => coordState' = "Commit")
        /\ (coordState = "Abort" => coordState' = "Abort")
      ]_vars

(***************************************************************************)
(* Liveness Properties (Require Weak Fairness on All Processes)            *)
(***************************************************************************)

\* R06 (Coordinator): The coordinator eventually reaches a final decision.
Progress ==
    <>(coordState \in {"Commit", "Abort"})

\* R06 (Participants): Every participant eventually commits or aborts.
\* Named ParticipantTermination because PlusCal auto-generates `Termination`
\* for process control-flow completion (<>(\A self \in ProcSet: pc[self] = "Done")).
ParticipantTermination ==
    <>(\A p \in Participants : states[p] \in {"Committed", "Aborted"})

=============================================================================
