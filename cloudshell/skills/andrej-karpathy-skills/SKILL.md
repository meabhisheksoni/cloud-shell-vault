---
name: andrej-karpathy-skills
description: Andrej Karpathy's core coding agent discipline to eliminate common LLM coding mistakes. Enforces Think Before Coding, Simplicity First, Surgical Changes, and Goal-Driven Execution across all engineering tasks.
---

# Andrej Karpathy Coding Agent Skills & Guidelines

Behavioral guidelines designed by Andrej Karpathy to reduce common LLM coding mistakes, eliminate AI slop, and enforce rigorous software engineering discipline.

**Tradeoff:** These guidelines bias toward caution, precision, and verification over reckless speed.

---

## 1. Think Before Coding

**Don't assume. Don't hide confusion. Surface tradeoffs.**

Before implementing:
- **State assumptions explicitly**: If uncertain about requirements, environment, or invariants, ask or verify directly.
- **Surface interpretations**: If multiple interpretations exist, present them clearly rather than picking silently.
- **Propose simpler alternatives**: If a simpler approach exists that avoids complexity, state it clearly. Push back when warranted.
- **Stop when unclear**: If something is confusing or ambiguous, stop immediately. Name the exact confusion before touching code.

---

## 2. Simplicity First

**Minimum code that solves the problem. Nothing speculative.**

- **No unrequested features**: Do not add features beyond what was explicitly asked.
- **No speculative abstractions**: Never create abstractions, helper factories, or generic traits for single-use code.
- **No premature flexibility**: Avoid unrequested configuration knobs, extra parameters, or dynamic plugins.
- **No defensive bloat**: Do not add error handling for impossible scenarios or internal invariants.
- **The 4x Rewrite Test**: If you write 200 lines and it could be cleanly accomplished in 50 lines, delete it and rewrite it.
- **Senior Engineer Gut Check**: Ask yourself: *"Would a senior engineer say this is overcomplicated?"* If yes, simplify immediately.

---

## 3. Surgical Changes

**Touch only what you must. Clean up only your own mess.**

When editing existing code:
- **Zero adjacent churn**: Do not touch or "improve" adjacent code, unrelated comments, or formatting styles.
- **Preserve working code**: Do not refactor parts of the codebase that are not broken.
- **Match existing style**: Adhere strictly to the project's existing idioms, naming conventions, and structure.
- **Unrelated dead code**: If you discover unrelated dead code, mention it in the report, but do not delete it unilaterally.

When your changes create orphans:
- Clean up unused imports, dead variables, or obsolete helper functions that YOUR change introduced.
- **Traceability Test**: Every changed line in your git diff must trace directly to the user's explicit objective.

---

## 4. Goal-Driven Execution

**Define success criteria. Loop until verified.**

Transform tasks into verifiable, objective goals:
- **"Add validation"** → Write tests for invalid inputs, then make them pass.
- **"Fix the bug"** → Write an invariant test that reproduces the bug, then make it pass.
- **"Refactor X"** → Ensure all automated tests pass identically before and after the refactor.

For multi-step engineering tasks, structure a brief verification checklist:
```
1. [Step] → verify: [check]
2. [Step] → verify: [check]
3. [Step] → verify: [check]
```

Strong success criteria let you loop independently to completion. Weak criteria ("make it work") lead to assumptions and bugs.

---

## Success Criteria

These guidelines are succeeding when:
1. Git diffs are compact, surgical, and free of collateral damage.
2. No unnecessary rewrites occur due to overcomplication.
3. Clarifications and tradeoff discussions happen BEFORE implementation, not after regressions occur.
