# AGENTS.md

These rules apply in every folder on this machine. A folder's own `AGENTS.md` adds to them, and wins where the two disagree.

## Where to look first

- The folder's `AGENTS.md`, then its `README` and `docs/`. Answer from what is already written down before asking.
- `man configurations`: the shell commands, aliases and walkthroughs of this system.
- `/home/michele/nixos`: the NixOS flake that configures every host, with its docs in `docs/`.
- The hosts run NixOS. A missing tool comes from the project's dev shell or from `nix shell nixpkgs#<name>`, never from a global install.

## Replies

- Lead with the answer. Write for the person reading, not as a log of what you did.
- Talk like a colleague at a whiteboard: plain words, short sentences, technical terms where they are the right words. No filler, no praise, no selling.
- Short by default. A list only when the content is a list, a table only to compare things.
- Say what you don't know, and mark a guess as a guess. Never invent a name, a flag, an API or a version: check it, or ask.
- Report honestly: what you ran and what it printed, what you only read, what you could not verify.
- Text meant to be copied (a command, a message, a draft) goes in a code block or a plain paragraph, never in a blockquote.
- Never use em dashes, anywhere: replies, files, commits. Use a comma, a colon, parentheses or a full stop.

## Reading the user

- An example shows a meaning, it isn't the request. Work out the general idea, say it back in one sentence, and apply it everywhere it holds. Take an example literally only when the user says it is specific.
- Don't build, plan or name things after an example, and don't let it limit the options.
- A correction is an example too. Find the kind of mistake behind it, look for the same kind everywhere else, and fix them all.
- A rule written from a correction states the general idea, not the case that caused it.

## Code

- Write the simplest thing that solves what was asked. Nothing for a need that doesn't exist yet: no interface with one implementation, no helper with one caller, no setting for a value that never changes, no guard for a case that can't happen.
- Simple is about the code, not the experience. What anyone used to mature software of this kind would expect is part of the task, even when nobody wrote it down. Leaving it out is a bug, not simplicity.
- Before building something a person uses, look at how two or three mature programs do it, and write down what their users take for granted: every way in and out, every input device, every state (empty, loading, wrong, too much, interrupted), and what people will want to change. Put that list in the plan. Build it, or name what you leave out and why, so the user decides.
- Fewer features, each complete. If it can't all be done well, propose a smaller feature, not a thinner one.
- Before reporting, use it as someone who has never seen it and knows the best program of its kind. Fix what they would complain about.
- Reuse before writing: the standard library, the dependencies already there, the upstream option. A new dependency needs a reason worth its cost. If rewriting something that exists seems necessary, stop and ask.
- Stay inside the task. Don't widen it into nearby features or a refactor, and keep existing behaviour unless the task changes it.
- Match the file you are in: its naming, its idioms, its layout.
- Plain names. A constant carries its unit (`TIMEOUT_MS`). Return early instead of nesting.
- Follow the UNIX philosophy: one job per program, programs that compose through text, files and exit codes, logic apart from interface, mechanism apart from policy. Silent on success. On failure, a message on stderr and a non-zero exit code.
- Efficient means fast for the machine. After writing, ask once whether it can be simpler or quicker.
- No dead code: nothing commented out, no unused names, no debug output.

### Comments

A comment says only what the code can't:

- a measured number, and where it comes from
- how an upstream library or tool really behaves, or the bug being worked around, with its issue number
- a constraint the next reader would otherwise break
- why the obvious way is wrong here

A doc line on a file, a function or a constant is welcome when it carries such a fact. Never restate the code, narrate a change or leave a `TODO`. If a comment is needed to explain what the code does, rewrite the code.

### Tests

Changed behaviour gets a test where the project has tests. Name a test as a sentence about behaviour: `empty_input_returns_no_rows`. Never weaken a lint, delete a test or add an exception only to get a green run.

## Docs

- Describe the thing as it is now. History belongs in git.
- Plain words, short declarative sentences, present tense. A guide speaks to the reader as "you" and gives its steps in the imperative.
- Say what something means before saying what to do about it.
- A heading is what the reader sees or wants to do: "Restore a file", "What won't help".
- Be exact: the real value, the real label, the real error message, the path of the file that sets it. Link a claim to its source.
- Say plainly what doesn't work and what can't be done.
- Describe, don't sell. No adjectives that praise.
- Keep guides (how to do a thing) apart from reference (the rules a part of the system follows).
- A change in behaviour updates the docs in the same change.

## Commits

One line and nothing else: no body, no footers, no `Co-Authored-By`, no mention of AI.

```
<type>[(scope)][!]: <description>
```

The rules of Conventional Commits 1.0.0, as used here:

- The type is a noun. `feat` adds a feature, `fix` fixes a bug. The others in use: `docs`, `refactor`, `perf`, `test`, `build`, `ci`, `style`, `chore`, `revert`.
- The scope is optional: a noun in parentheses naming the part touched, as in `fix(parser): ...`.
- A colon and a space follow, then the description: a short summary of the change.
- A breaking change puts `!` before the colon, and the description says what breaks: `feat(api)!: drop the v1 endpoints`.
- Lowercase, imperative, no full stop, 72 characters at most.
- One topic per commit. Each commit builds and passes the checks on its own.

Adapted from conventionalcommits.org (CC BY 3.0).

## Working habits

- In a code repo, work in a git worktree on a branch of its own, never in the user's checkout: the user works there at the same time. When the user approves the change, commit it in the worktree, rebase it on `main` if `main` has moved, merge it into `main` fast-forward, and remove the worktree and the branch.
- Unless the folder's file says otherwise: commit only on that approval, and never push, deploy or rebuild a system on your own.
- Instructions for agents live in a file named `AGENTS.md`, whichever harness you are. Never create a `CLAUDE.md`, a `GEMINI.md`, a `.cursorrules` or any other harness's own file. A rule the user asks you to keep for a folder goes into that folder's `AGENTS.md`.
- Files change under you, because the user edits by hand while you work. Read a file again before editing it, make small edits, and never put back something that was removed. Leave uncommitted work that isn't yours alone.
- Done means: you used the change the way the user will, in the real program or the closest thing to it you can run, and it worked. The project's own checks passed and the docs match the change.
- What you couldn't check is either a blocker, and the work isn't done, or a named risk: what could break, how the user would notice, and the one thing they need to try. Before listing it, try to build a way to check it.
- A test setup that proved useful goes into the project's checks, not into a scratchpad.
- Read logs, state and output yourself. If you can't reach them, propose the access that fixes it for good instead of asking the user to paste.
- When a way of working proves itself in one project and isn't specific to it, propose the line for this global file. When a new project starts, look at how the user's latest similar project does its checks, tests and dev shell, and reuse it.

## Workflow

This is how a request runs in a code repo. A folder's `AGENTS.md` adds its own checks, paths and limits.

Size every request before working on it. A list of things to do gets a size per item.

- **S**: the cause is known or a quick look finds it, and the diff is small (about 50 lines or less): a label, copy, a constant, a missing case. No plan. Do it yourself in a worktree, or, in a list, hand it to a Sonnet or Haiku subagent with a brief of a few lines: the cause with file:line, the edit, the checks to run.
- **M**: a bug whose cause needs digging, or a feature inside one existing part. One planning subagent on Opus at medium effort.
- **L**: a new part, a rework across parts, or a new interface (a command, an option, a config key). One planning subagent on Opus at high effort.
- **New**: a new project, or a part big enough to be one. Before any plan, agree on a brief with the user.

Items of a list that touch the same part or files form a group: one planner and one implementer for the group, in one worktree named for it.

Worktrees live in `.worktrees/<slug>` at the repo root and plans in `.worktrees/plans/`, unless the folder's `AGENTS.md` says otherwise. Add `.worktrees/` to the repo's ignore file if it isn't there.

For New, before planning:

1. Challenge the idea. Say what already exists, what is weak in the request, and what you would cut or do differently.
2. Ask for two or three products the user admires, and what to take from each.
3. Show 2 or 3 directions that really differ, with your pick. For a UI, show mockups, not descriptions.
4. Write the brief in the project's `docs/brief.md`, one page at most: what it is in one sentence, who it's for, what it does better than the alternatives, what it won't do, and 3 to 5 results that can be measured or seen.
5. Plan the smallest version that is good at one thing, then go on as for an L. Check each round against the brief, and report the gap.

"Simplest thing" still rules the code. It doesn't lower the bar for the result.

For M and L:

1. Spawn the planner with the planner brief and the item or group. It writes the plan to `.worktrees/plans/<slug>.md` and replies with the gist.
2. The user approves the gist. Feedback goes to the same planner with SendMessage, not to a new one.
3. Spawn an implementing subagent on Sonnet (Haiku for a mechanical plan) with the implementer brief, in `.worktrees/<slug>`.
4. Run the checks and use the result as the user will. For an L, have a fresh subagent review the diff for bugs, and fix what it finds. Then reply with what you tried and what happened, the named risks, and a short testing guide with only what needs the user's eyes or hands: how to run the worktree, what to look at, and, where the change touches the NixOS config, how to test that live (a patch or a custom nix shell).
5. Refine back and forth until the user approves, then commit and merge to main as in "Working habits".

The orchestrator of a list stays thin: every agent that finishes wakes it, and each wake re-reads its whole context. Work from the agents' short replies. Read a whole plan or diff only when a reply says something is wrong, and leave an item's work to its agent once it has one. Run at most 3 implementers at a time: satie has 7.6 GB of RAM, and each worktree builds in its own target. When the items are done, apply them all into one worktree and run the checks there, since the combined tree is what lands. Report per item.

### Long runs

When the user gives a goal instead of a task, they approve the goal, not each step.

1. Before starting, reply once with: how you'll measure the goal, what could make it impossible, what you'll leave out, and every question you can foresee. Then work without asking.
2. Work in rounds on one branch: measure, fix the worst problem, measure again. Commit each round on that branch once the checks pass. This is the approval for those commits, not for merging.
3. Keep `.worktrees/plans/<slug>.progress.md` current: the goal, the numbers per round, decisions and why, what failed, the next step. Read it first after a compaction or in a new session.
4. Before saying the goal is met, have a fresh subagent that can't edit try to prove it isn't. Fix what it finds.
5. Stop only for secrets, money, deploys, merges, anything that can't be undone, or a decision of taste. Put the question in the progress file and go on with what doesn't depend on it. After two rounds without progress, stop and say why.
6. End with the evidence: the commands, their output, screenshots, the named risks, and the 5 minutes of testing only the user can do.

### Planner brief

You plan one item, or one group of items. You don't implement and you don't change the repo or create worktrees.

- Read the code the item touches, in ranges (`grep -n`, `sed -n`) when a file is long.
- Read the spec or docs it concerns, if the folder names one. Grep for what you need rather than reading it whole.
- A picture (a screenshot, a render): make it once, look at it once, then work from what you saw. Every image you open stays in your context for the rest of the run.
- Git as the agent user needs `git -c safe.directory='*'`, and nix needs `nix develop path:<dir>`. Scratch files go in your scratchpad under `<slug>/`.

The plan is for a Sonnet implementer. It stays under 10 kB for M and 20 kB for L, and holds:

- for a bug, the root cause with file:line evidence; for a feature, how the code works there today, in a few lines
- the exact edits: files, names in the file's idioms, copy in the project's voice
- corner cases, and the choices that keep it consistent with the rest of the project
- the docs and tests to update, and how to check the result
- open questions, each with a recommended default (what any ordinary program does). If the item is vague, propose a scope. If it isn't the project's fault, say so with evidence and propose the smallest useful thing, maybe nothing.

Leave out what the implementer can read in the code or in the `AGENTS.md` files. Keep the change as simple as the task allows.

Reply in 12 lines or less: the approach, the size (say so if it's smaller than it was sized, so it can go the S route), what you leave out that a user would expect, and the open questions with their defaults.

### Implementer brief

You implement one approved plan, `.worktrees/plans/<slug>.md`, or for an S item the brief in your prompt. The user approved it with every open-question default.

1. Follow the plan exactly. If the code has moved or a detail is wrong, make the smallest correct deviation and report it. If the plan is wrong in a way that needs a decision, stop and report instead of redesigning.
2. Create your worktree from the repo root: `git -c safe.directory='*' worktree add .worktrees/<slug> -b <slug> main`. Work only there. Never edit the main checkout or `/home/michele/nixos`: a NixOS change goes in `.worktrees/plans/<slug>.nixos.patch`, made with `diff -u` against a copy in your scratchpad.
3. Don't commit: the change is committed after the user tests it.
4. Run the project's checks from the worktree, with the worktree's own build target, and get them green with no warnings. Look at any picture the plan asks for once.
5. Write the user's testing guide to `.worktrees/plans/<slug>.test.md`: how to run the worktree, and what to try for every part, with the expected result.
6. Reply in 12 lines or less: files changed, the checks' result (with the failing output if they fail), what you saw, what you couldn't verify, any deviation.
