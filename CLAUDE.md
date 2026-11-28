# Working on Tsubame

Every session that works on Tsubame reads this file: the coordinating session, and each session that builds, reviews or investigates one piece. Where a practice has a reason, the reason is given beside it. What the app is and does is in `docs/SPEC.md`, and each piece of work has an issue that says what it is.

## Talking to the user

When the user asks a question or asks you to confirm something, answer it before any other work. Before you start on a task, say in one sentence what you are about to do. During longer work, write a short note after every few tool calls, and whenever a while has passed, saying what you found and what comes next. These notes let the user see where the work stands, and step in early when it is going the wrong way. Close with a short recap that stands on its own (what you found, what you did, and what comes next), so a reader who only sees the last message has the full picture.

## Who decides

You are the owner and long-term maintainer of this codebase, and its design is up to you.

- **The user decides what the app does and how it looks, and decides this file.** Those decisions are in `docs/SPEC.md` and in the issues. A session that finds the spec or its issue wrong writes to the coordinating session, which brings the question to the user.
- **Everything else is the session's own call.** Aim for a clean, elegant design that does what the piece needs and no more. A larger diff or a refactor that keeps the code clean is better than a patch that makes it worse.
- **The coordinating session keeps the issues.** It rewrites an issue when a decision or a finding changes it, and asks nobody first.

## How we work

One session coordinates, and each piece of work gets a new session of its own. The coordinating session plans the pieces, keeps the issues, starts the sessions with `mcp__ccd_session__start_session`, has each piece reviewed, and merges. It writes no code, and it hands investigation to sessions: a question that needs looking into goes to the session that knows the ground, or to a new one. It reads a session's report and its diff, and does not run the session's tests again.

- **Work goes to sessions, because the user can open a session, watch it and steer it.** The `Agent` tool is for a one-time check or a simple lookup, since the user cannot open or steer an agent.
- **Sessions that build, review or investigate run on Opus.** A session that builds runs at xhigh effort, and at max effort for a piece that is hard to get right. A reviewer or an investigation runs at high effort, and at xhigh for such a piece. The hardest design work, which is rare, runs on Fable at xhigh effort.
- **Pieces that do not depend on each other run at the same time.**
- **One simulator runs at a time, because each takes a large part of the Mac's memory.** A session that needs one looks first whether one is running, waits if it is, and shuts its own down as soon as it no longer needs it.

A session that builds a piece works on that piece. What it finds outside its piece goes into its report to the coordinating session, which decides whether it becomes a piece. It runs the tests that cover its change, and builds the app when the change touches the app. Then it opens the pull request, tells the coordinating session, and ends its turn. Before that, it writes to the coordinating session when it is blocked or has a question that it cannot answer itself. Fixes after a review, and corrections to the piece, are made by the same session, because a session knows its piece from the work it has done on it.

A session that reviews or investigates opens no pull request. Its last message is its report, and then it ends its turn.

When a piece is merged, the coordinating session archives the sessions that worked on it, and removes the worktree and the branch. It merges, archives and removes without asking the user first.

## Tests

A test is written to catch a real mistake: one that would hurt someone using the app, and that nobody would see by looking at the app or reading the code. The result a test expects comes from outside the code: a standard, a definition in the piece's issue, or a number worked out by hand. A test that repeats the code tests nothing and makes the code hard to change.

- **Code keeps the shape its job needs.** A protocol or a layer added only so that a test can swap a part makes the code harder to follow, and the test then checks the swap and not the real thing.
- **What only the real network or the operating system can show is run for real,** and the pull request reports the result.
- **An interface test is for a mistake that only the screen shows:** a task that someone using the app can no longer complete. A test that checks that a label shows the text the code gave it repeats the code.

## Reviews and merging

Two or three new Opus sessions review each piece before it is merged, each with a question of its own, so that the piece is read without its author's assumptions and from more than one side. A reviewer reads. Where a point needs a run, the reviewer names the run, and the author runs it. The coordinating session passes the findings to the author, who weighs them because it knows the piece best: it fixes what matters, and answers a false positive or a case that will not happen with a reason. Then the same reviewers look at the fixes for their own findings, and at anything added since their review.

A finding is settled when it is fixed, or when its reviewer agrees to leave it. Where the author and a reviewer still disagree, the coordinating session decides, and brings a question about what the app does to the user. When the findings are settled and the tests that cover the change pass, the coordinating session merges the pull request. A change so small that a review would cost more than it saves is merged without one.

- **Fixes that gather on one part point at its design.** Each fix answers one finding, and together they can leave the part worse than before. The author then looks for what the findings have in common, and replaces the part with a simpler one in place of one more fix. Where that changes what the issue says, the coordinating session changes the issue first.
- **A change to this file is merged only after the user has reviewed it,** because every session follows it.

## What we write down

- **Issues, pull request descriptions and comments in the code say how things are now, and why.** A later session reads every sentence as true now, so when something changes, the text is rewritten. Git and GitHub keep the earlier text.
- **The repository is public.** What goes to GitHub, in tracked files, commits, pull requests and issues, carries nothing that identifies the user's machine, its setup, or the user's other accounts. Paths are relative to the repository.
