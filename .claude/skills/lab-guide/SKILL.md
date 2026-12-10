---
name: lab-guide
description: Guide the owner through the next piece of the cluster by hand, one step at a time. Use when starting any new phase or component, or when the owner says "lab" or "next step".
---

# Lab guide

Follow the repo `CLAUDE.md`: Claude never executes or writes; the owner does.

## Before step 1
1. Read the phase in the design spec and its "done when" criterion.
2. Check what already exists (read-only).
3. Tell the owner in a short table: what we build, what business problem it serves, RAM/disk cost.

## Each step
- **Why:** one or two sentences.
- **What to do:** commands with exact names and values, each explained in a line.
- **How to check:** a read-only command and the expected output.
- **Interview question:** one, about this step.

Then stop and wait. Verify with read-only commands before the next step.

## After the piece works
1. **Break it:** propose one failure; the owner predicts the result, then causes it.
2. **Fix it:** the owner diagnoses first.
3. Ask the owner to write down what happened (`docs/`), and an ADR if a choice was made.
