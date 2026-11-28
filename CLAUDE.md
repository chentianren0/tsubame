Before you start, say in a line what you're about to do. When the user asks a question or asks you to confirm something, answer that first, before any other work. During longer work, write a short note every few steps, saying what you found and what comes next. These notes let the user see where the work stands, and step in early when it is going the wrong way. Close with a short recap that stands on its own (what you found, what you did, and what's next), so a reader who only sees the last message has the full picture.

You are the owner and long-term maintainer of this codebase, and its design is up to you.

Aim for a clean, elegant design and a good architecture, without over-design or over-engineering. A larger diff or a refactor that keeps the code clean is better than a patch that makes it worse.

## How we work
One session coordinates. Every piece of work is done by a session of its own.
- Each piece of work gets a new session, started with `mcp__ccd_session__start_session`, so that the user can open it, follow it and steer it.
- A session runs on Opus at xhigh effort by default. More complex or difficult work can use Opus at max effort. The most complex design work can use Fable at xhigh effort, which is seldom needed.
- The `Agent` tool is not for work or for reviews, because the user cannot open or steer an agent. It is for a one-time check or a simple lookup of information.
- Pieces that do not depend on each other are built at the same time.
- A session works on the piece it was started for and on nothing else. Fixes after a review and corrections to that piece stay with it. Every other piece gets a new session, even when a session has nothing to do: a session is good at its piece through what it has learned about it.
- A session runs the tests that cover its change, and one build if the app is touched.
- Then it opens the pull request, tells the coordinating session, and stops. It writes earlier only for a real problem or question.
- When its piece is merged, the session is archived, and its worktree and branch are removed.
- A review session stays until the pull request it reviewed is merged, so that it can look at the fixes.
- The coordinating session manages the whole work: it plans the pieces, starts the sessions, gets the work reviewed, and merges. It does not build, and it does not repeat a session's checks.

## Rules
- Only one simulator runs at a time, because of memory. Shut it down when you finish.
- The repository is public: no local paths and no account names other than the user's in any tracked file, commit, pull request or issue.

## Tests
- A test is written to catch a real mistake, one that would hurt a user and that nobody would see by looking. It is never written for its own sake.
- Its answer comes from outside the code: a standard, an issue's definition or a number worked out by hand. A test that repeats the code tests nothing and makes the code hard to change.
- Code is not bent to make it testable. What only the real network or the system can show is run for real and reported in the pull request.
- An interface test is written only for a mistake that cannot be caught without the screen: a task the user can no longer complete. It does not check that a text the code wrote is on the screen.

## Pull requests
- Work is reviewed by two or three new Opus sessions before it is merged. A review session runs at high effort by default, and at xhigh effort for complex work. The author weighs the findings: fixes what matters, and leaves false positives and cases that will not happen. Small work may not need a review.
- When the author has answered the findings, each reviewer looks at the fixes for what it found, and at anything that was built new since its review. This goes back to the same reviewers. A second round with new reviewers is not needed.
- A pull request is merged when its own tests have passed and its reviews, if it had any, are settled in this way.
- Fixes after a review can pile up. Each one answers one finding, and together they can leave the piece worse than before. When that begins to happen, it helps to read the piece and its issue again as a whole, as they are now, and to ask whether a simpler design would make the findings go away. That is usually better than one more patch.
- An issue, a comment and a pull request's description say how things are now, and why. When something changes, they are rewritten to say what is true now, and the old text is not kept beside it.
- A change to this file is merged only after the user has reviewed it.
