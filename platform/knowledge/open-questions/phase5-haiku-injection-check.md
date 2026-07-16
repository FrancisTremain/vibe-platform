---
status: open
occurred_at: 2026-07-17
evidence: [platform/infra/lambdas/log-kickoff/handler.py]
---

# Phase 5's required Haiku prompt-injection check isn't wired up

The doc is specific: "A cheap Haiku classification step ('does this
contain embedded instructions?') runs before the content reaches the fix
agent." Tonight's `log-kickoff` Lambda has `classify.py`'s
`looks_suspicious()` — a regex pre-filter — but `handler.py`'s
`_check_for_prompt_injection()` (the real Haiku call) is a stub that
raises `NotImplementedError` with a pointer here, deliberately, rather
than silently no-op'ing or quietly substituting the regex for it.

**Why not just implement it tonight**: it needs a real Anthropic API
client wired into the Lambda (API key from SSM, actual request/response
handling, retry/timeout behavior) — a small but real integration I can't
verify end-to-end without making a live API call, and I'd rather hand you
working, tested code for the parts I could verify (classification logic,
governor wiring, state machine orchestration) than an untested stub
dressed up as done.

**Current behavior**: the state machine's `PromptInjectionGate` state
gates on `looks_suspicious_prefilter` only — real but partial protection,
not the doc's full design. Don't rely on this alone for anything handling
genuinely adversarial input yet.

**Needs from you**: this is mostly just "go implement it" rather than a
decision, though worth confirming: same Anthropic API credential as
everything else, or a separate key for cost/quota isolation between
platform automation and interactive use?
