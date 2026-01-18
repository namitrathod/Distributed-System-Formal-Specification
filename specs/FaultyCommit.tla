---------------------------- MODULE FaultyCommit ----------------------------
(***************************************************************************)
(* Intentionally Faulty Two-Phase Commit Specification                     *)
(*                                                                         *)
(* Introduces a single protocol-design defect in the coordinator's commit  *)
(* rule: instead of requiring UNANIMOUS Yes votes (\A), the coordinator    *)
(* commits if AT LEAST ONE participant voted Yes (\E).                     *)
(*                                                                         *)
(* Rejecting participants still immediately enter the irreversible         *)
(* "Aborted" state and never subsequently commit. As a result, TLC finds   *)
(* counterexamples violating both CommitValidity and Atomicity.            *)
(***************************************************************************)

CONSTANT Participants

ASSUME Participants /= {}
ASSUME "coord" \notin Participants

(* --algorithm FaultyCommit

variables
    states = [p \in Participants |-> "Working"],
    votes = [p \in Participants |-> "None"],
    coordState = "Undecided";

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
            \* Rejecting participant unilaterally aborts and terminates
            states[self] := "Aborted";
            votes[self] := "No";
        end either;
end process;

fair process coordinator = "coord"
begin
    CoordDecide:
        await \A p \in Participants : votes[p] /= "None";
        \* INTENTIONAL BUG: uses existential (\E) instead of universal (\A)
        if \E p \in Participants : votes[p] = "Yes" then
            coordState := "Commit";
        else
            coordState := "Abort";
        end if;
end process;

end algorithm; *)
\* BEGIN TRANSLATION (chksum(pcal) = "5d5dc4bc" /\ chksum(tla) = "b48d5af2")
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
               /\ IF \E p \in Participants : votes[p] = "Yes"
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
(* Safety Properties (Identical to TwoPhaseCommit.tla)                     *)
(***************************************************************************)

TypeOK ==
    /\ states \in [Participants -> {"Working", "Prepared", "Committed", "Aborted"}]
    /\ votes \in [Participants -> {"None", "Yes", "No"}]
    /\ coordState \in {"Undecided", "Commit", "Abort"}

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

=============================================================================
