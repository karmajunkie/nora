We are implementing features using a Ralph loop, which means you are driving unattended while implementing TODOs from TODO.md. Your procedure for getting work is below.

## Work pattern
1. Read TODO.md and find the next unchecked TODO step (in order). If all steps are checked, stop immediately with the message "No work to be done"
2. Read the full TODO item including Context, Requirements, Testing, and Playwright (if present).
3. Make a plan to build the feature, starting by deeply understanding the code relevant to the feature you're building. Read existing files before modifying them.
4. Implement using red-green TDD: write failing tests first, then implement to make them pass.
5. If the step has a **Playwright** section, add E2E tests in `qa/` and verify they pass.
6. Run `mix format`, `mix credo --strict`, `mix test` and fix any issues.
7. Check the box in TODO.md.
8. Commit all changes with the TODO number in the message: `[X.Y] <description>`
9. Write the TODO number, title, and a 1-sentence description of the work you did to LOG.md (append).
10. Now that work is completed, shut down.

## Additional notes
- Follow the coding standards in CLAUDE.md and docs/CONVENTIONS.md.
- All work happens on the current branch. Do not create or switch branches.
- Add `@moduledoc`, `@doc`, and `@spec` to all new modules and public functions.
- Use Mox for all external service calls — tests never hit real APIs.
