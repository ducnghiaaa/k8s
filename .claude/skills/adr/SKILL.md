---
name: adr
description: Coach the owner to write an Architecture Decision Record in docs/adr/ for a non-obvious cluster choice. Use when a design choice is made or the owner asks for an ADR.
---

# ADR coaching

The owner writes the file `docs/adr/NNNN-<short-kebab-title>.md`. Claude asks and reviews,
it does not write it.

Sections, in Vietnamese:

    # NNNN. <Title>
    - Ngày / Trạng thái
    ## Bối cảnh      (problem and constraints)
    ## Các phương án (table: option, RAM/effort cost, pros, cons)
    ## Quyết định
    ## Lý do
    ## Hệ quả        (what we accept, when to revisit)

Review questions: Is there a real second option? Are the costs measured or guessed?
Would the owner defend this line in an interview? Keep it to one page.
