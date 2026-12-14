# Prompts to paste into your AI agent
(Rules live in AGENTS.md / CLAUDE.md; skills in .claude/skills. These are the short task prompts.)

## Session starter (once)
Read AGENTS.md and every file in .claude/skills. Confirm the invariants and the scope-lock modes back to me in 5 lines. Run `lua5.4 tests/run.lua` and report. Don't change anything yet.

## Scope-locked task
MODE: stadium
Goal: <what you want>.
Only touch the files allowed for this mode. Before finishing run tools/scope_check.sh stadium and lua5.4 tests/run.lua and show both outputs. If you need an out-of-scope file, stop and ask.

## Free mode (you decide)
MODE: free
Goal: <what you want>. Invariants in AGENTS.md still apply. Keep the diff small and run the tests.

## Review / audit
MODE: review (read-only). Audit the repo against AGENTS.md invariants and list violations with file:line. Change nothing.
