# platform/knowledge — schema contract

Every entry in `candidates/`, `patterns/`, `anti-patterns/`, `experiments/`,
`open-questions/`, and `assumptions/` is a single Markdown file with this
frontmatter:

```yaml
---
status: open | resolved | superseded
confidence: low | medium | high      # omit for open-questions
times_cited: 0                        # bumped by referencing entries
occurred_at: 2026-07-17               # when the underlying event happened
last_reinforced_at: 2026-07-17        # bumped on each citation
evidence: []                          # links/paths to what backs this
---
```

## Directory meanings

- `inbox/` — raw signal, write-only for agents in routine operation. Never
  read back in a routine query.
- `candidates/` — proposed generalization, not yet cross-app-proven.
- `patterns/` — promoted, cross-app evidence, trusted. Promotion requires
  citation by more than one app (or, pre-multi-app, explicit human sign-off).
- `anti-patterns/` — promoted failure modes. Human-gated promotion only,
  always.
- `experiments/` — hypothesis → method → result.
- `open-questions/` — **decisions only a human can or should make.**
  Building continues around them, but the decision itself is deferred.
  Each entry states the question, the options considered, what's blocked
  by not deciding, and a recommendation if there is an obvious one.
- `assumptions/` — **decisions an agent made unilaterally** because they
  weren't judged critical enough to block on. Each entry states what was
  decided, why, what the alternative would have been, and how to reverse
  it if the human disagrees later. These are provisional by construction —
  expect some to get overturned.
- `archive/` — decayed/superseded, excluded from default scope.

## When to write to open-questions/ vs assumptions/

Ask: **if this turns out wrong, is the cost of being wrong cheap and local,
or expensive/wide-reaching/hard to reverse?**

- Cheap, local, reversible (a variable default, a naming convention, a
  retention period, an internal directory layout) → decide it, note it in
  `assumptions/`, keep moving.
- Expensive, irreversible, security/cost/identity-relevant, or requires
  information only the human has (a domain name, a budget ceiling, a
  business rule) → do not decide it. Write it to `open-questions/`,
  build around the gap if possible, move to other work.
