# Triage Labels

The skills speak in terms of five canonical triage roles. This file maps
those roles to the actual label strings used in this repo's issue tracker.

## Triage roles

| Label in mattpocock/skills | Label in our tracker | Meaning                                  | When it is applied |
| -------------------------- | -------------------- | ---------------------------------------- | ------------------- |
| `needs-triage`              | `needs-triage`       | Maintainer needs to evaluate this issue  | An unlabeled issue has arrived and has not yet been evaluated. This is the normal first state for a new issue. |
| `needs-info`                | `needs-info`         | Waiting on reporter for more information  | Triage has established what is known but cannot decide or brief the work until the reporter answers specific, actionable questions. Returns to `needs-triage` once the reporter replies. |
| `ready-for-agent`           | `ready-for-agent`    | Fully specified, ready for an AFK agent   | The issue is fully specified (including an agent-ready brief where required) and an agent can implement it without further human input. |
| `ready-for-human`           | `ready-for-human`    | Requires human implementation             | The work needs a human: judgment calls, external access, design decisions, or manual testing that cannot be delegated. |
| `wontfix`                   | `wontfix`            | Will not be actioned                       | The issue is already implemented, rejected, or otherwise decided against. The issue is closed with a comment explaining why. |

When a skill mentions a role (e.g. "apply the AFK-ready triage label"), use
the corresponding label string from this table. The five triage roles above
are the default vocabulary from the `setup-matt-pocock-skills` template; in
this repo each role's label string is identical to its canonical name. Edit
the "Label in our tracker" column only if the tracker ever adopts different
label strings.

An issue should carry exactly one triage state at a time. If state labels
conflict, flag the conflict and ask the maintainer before changing anything.

## Pipeline-state labels (`agent:*`)

Separately from the triage roles, an `agent:*` label records which agent in
the dev fleet currently owns the issue. The four pipeline-state labels are:

| Label           | Meaning |
| --------------- | ------- |
| `agent:porter`  | Porter is triaging the issue and preparing it for build (for example, creating a build card). |
| `agent:forge`   | Forge is implementing the issue. |
| `agent:sentry`  | Sentry is independently reviewing the implementation. |
| `agent:vera`    | Vera is working on the issue in her stage of the pipeline. |

**Exactly one `agent:*` label per issue.** When ownership changes, remove the
previous `agent:*` label and add the new one; never leave two `agent:*` labels
on the same issue. These labels are pipeline bookkeeping, not triage state:
they say *who* is working on an issue, while the five roles above say *what
stage of triage* the issue is in.

All nine labels documented here — the five triage roles and the four
`agent:*` labels — already exist on `03c/spanners-data`. Do not rename,
delete, or recolor them; if a label is missing, recreate it with the standard
name rather than inventing a new vocabulary.
