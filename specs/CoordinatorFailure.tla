------------------------- MODULE CoordinatorFailure -------------------------
(***************************************************************************)
(* Two-Phase Commit with Permanent Coordinator Crash-Stop Failure          *)
(*                                                                         *)
(* Extends the correct Two-Phase Commit protocol with a single failure     *)
(* transition: the coordinator can permanently crash (coordAlive := FALSE) *)
(* before issuing a decision.                                              *)
(*                                                                         *)
(* Demonstrates the classic "blocking" property of Two-Phase Commit:       *)
(*   - All safety properties (TypeOK, Atomicity, CommitValidity,           *)
(*     DecisionConsistency, DecisionIrreversibility) STILL PASS.           *)
(*   - Liveness properties (Progress, Termination) FAIL because Prepared   *)
(*     participants wait indefinitely for the crashed coordinator.         *)
(***************************************************************************)

CONSTANT Participants

ASSUME Participants /= {}
ASSUME "coord" \notin Participants

(* --algorithm CoordinatorFailure

variables
    states = [p \in Participants |-> "Working"],
    votes = [p \in Participants |-> "None"],
    coordState = "Undecided",
    coordAlive = TRUE;

fair process participant \in Participants
begin
    Vote:
        either
            states[self] := "Prepared";
            votes[self] := "Yes";
            WaitDecision:
                await coordState \in {"Commit", "Abort"};
                if coordState = "Commit" then
                    states[self] := "Committed";
                else
                    states[self] := "Aborted";
                end if;
        or
            states[self] := "Aborted";
            votes[self] := "No";
        end either;
end process;

fair process coordinator = "coord"
begin
    CoordStep:
        either
            \* Normal unanimous decision path (identical to TwoPhaseCommit)
            await \A p \in Participants : votes[p] /= "None";
            if \A p \in Participants : votes[p] = "Yes" then
                coordState := "Commit";
            else
                coordState := "Abort";
            end if;
        or
            \* Permanent crash-stop failure before deciding
            coordAlive := FALSE;
        end either;
end process;

end algorithm; *)
\* BEGIN TRANSLATION (chksum(pcal) = "dd49fb76" /\ chksum(tla) = "6ec8bb4")
VARIABLES states, votes, coordState, coordAlive, pc

vars == << states, votes, coordState, coordAlive, pc >>

ProcSet == (Participants) \cup {"coord"}

Init == (* Global variables *)
        /\ states = [p \in Participants |-> "Working"]
        /\ votes = [p \in Participants |-> "None"]
        /\ coordState = "Undecided"
        /\ coordAlive = TRUE
        /\ pc = [self \in ProcSet |-> CASE self \in Participants -> "Vote"
                                        [] self = "coord" -> "CoordStep"]

Vote(self) == /\ pc[self] = "Vote"
              /\ \/ /\ states' = [states EXCEPT ![self] = "Prepared"]
                    /\ votes' = [votes EXCEPT ![self] = "Yes"]
                    /\ pc' = [pc EXCEPT ![self] = "WaitDecision"]
                 \/ /\ states' = [states EXCEPT ![self] = "Aborted"]
                    /\ votes' = [votes EXCEPT ![self] = "No"]
                    /\ pc' = [pc EXCEPT ![self] = "Done"]
              /\ UNCHANGED << coordState, coordAlive >>

WaitDecision(self) == /\ pc[self] = "WaitDecision"
                      /\ coordState \in {"Commit", "Abort"}
                      /\ IF coordState = "Commit"
                            THEN /\ states' = [states EXCEPT ![self] = "Committed"]
                            ELSE /\ states' = [states EXCEPT ![self] = "Aborted"]
                      /\ pc' = [pc EXCEPT ![self] = "Done"]
                      /\ UNCHANGED << votes, coordState, coordAlive >>

participant(self) == Vote(self) \/ WaitDecision(self)

CoordStep == /\ pc["coord"] = "CoordStep"
             /\ \/ /\ \A p \in Participants : votes[p] /= "None"
                   /\ IF \A p \in Participants : votes[p] = "Yes"
                         THEN /\ coordState' = "Commit"
                         ELSE /\ coordState' = "Abort"
                   /\ UNCHANGED coordAlive
                \/ /\ coordAlive' = FALSE
                   /\ UNCHANGED coordState
             /\ pc' = [pc EXCEPT !["coord"] = "Done"]
             /\ UNCHANGED << states, votes >>

coordinator == CoordStep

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
(* Safety Properties                                                       *)
(***************************************************************************)

TypeOK ==
    /\ states \in [Participants -> {"Working", "Prepared", "Committed", "Aborted"}]
    /\ votes \in [Participants -> {"None", "Yes", "No"}]
    /\ coordState \in {"Undecided", "Commit", "Abort"}
    /\ coordAlive \in BOOLEAN

Atomicity ==
    ~(\E p, q \in Participants :
        states[p] = "Committed" /\
        states[q] = "Aborted")

CommitValidity ==
    (coordState = "Commit" \/ (\E p \in Participants : states[p] = "Committed"))
        => (\A p \in Participants : votes[p] = "Yes")

DecisionConsistency ==
    /\ (\A p \in Participants : states[p] = "Committed" => coordState = "Commit")
    /\ (\A p \in Participants : states[p] = "Aborted" => coordState /= "Commit")

DecisionIrreversibility ==
    [][ /\ (\A p \in Participants :
                states[p] = "Committed" => states'[p] = "Committed")
        /\ (\A p \in Participants :
                states[p] = "Aborted" => states'[p] = "Aborted")
        /\ (coordState = "Commit" => coordState' = "Commit")
        /\ (coordState = "Abort" => coordState' = "Abort")
      ]_vars

(***************************************************************************)
(* Liveness Properties                                                     *)
(***************************************************************************)

Progress ==
    <>(coordState \in {"Commit", "Abort"})

\* Named ParticipantTermination to avoid colliding with PlusCal's built-in Termination.
ParticipantTermination ==
    <>(\A p \in Participants : states[p] \in {"Committed", "Aborted"})

=============================================================================
