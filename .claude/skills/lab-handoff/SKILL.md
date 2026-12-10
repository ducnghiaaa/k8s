---
name: lab-handoff
description: Help the owner update docs/HANDOFF.md at the end of a session or after a milestone. Use when the owner says "handoff", is about to stop, or finished a phase.
---

# Lab handoff

1. Check the real state first (read-only): `git status -sb`, `kubectl get nodes`,
   `kubectl get pods -A` for anything not Running.
2. Tell the owner what changed and what differs from the current `docs/HANDOFF.md`.
3. The owner edits the file. Sections: Status · Done · Next step (exact) · Traps found ·
   How to roll back. One absolute date at the top.
4. Remind: no secrets (public repo). The owner commits.
