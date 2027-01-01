![Bosun: All tickets on deck. The Bosun board in front of a painted sea](docs/images/hero.jpg)

# Bosun

A native Mac app that shows the tickets in your Git repos as a Kanban board.

Every ticket is a Markdown file. Bosun reads those files, draws the board and writes your changes back: one line in the file, one commit, one push in the background. There is no database, no account and no server. I built it for working with AI agents: Claude Code writes and works on the same files that you see as cards.

![The Bosun board with the columns Blocked, Open, Planned and In Progress](docs/images/board.jpg)

## Download

[Download the latest version](https://github.com/maxsteinwender/bosun/releases/latest), open the disk image and drag Bosun into your Applications folder.

- macOS 26 or later, Apple silicon or Intel
- Git, for commits and history. Bosun offers Apple's installer if it is missing. Boards work without it.
- English and German

**Problems on first launch?** Go to System Settings › Privacy & Security, scroll down and click "Open Anyway". You only need to do this once.

**Updates** install right in the app. On the second launch, Bosun asks whether it may look for them on its own. After an update, macOS may ask again whether Bosun can access your folders.

No repo with tickets yet? Choose "Try the sample board" in the welcome window.

## What it does

**The board**

- **Boards for all your repos.** Pick your projects folder once and Bosun finds every repo with a backlog, now and later.
- **Moving a card is a commit.** Drag a card and the `status` line in its file changes. Undo with ⌘Z.
- **New tickets.** ⌘N creates the file with the next free number and the fields your repo uses.
- **Search and filters.** Find tickets by ID, title, severity or target, or show only what is ready to start.
- **Dependencies.** Cards show which ticket they are waiting for and how many are waiting for them.
- **Your columns.** A small `board.yml` in the repo defines columns, colors, symbols and allowed moves. In the app you can rename, hide and reorder them just for yourself.

**Working with agents and Git**

- **Live.** When an agent or an editor changes a file, the board follows right away and tells you what moved.
- **Handing over to Claude.** Copy the start prompt for a ticket or open it in Claude Desktop. Bosun shows which ticket Claude Code is working on.
- **Ready for review.** You get a notification when a ticket moves to review. The menu bar icon lists them for all projects.
- **In sync.** New tickets from the remote arrive on their own. If code is coming along too, Bosun asks first.
- **History from Git.** Who moved what and when, across all projects: you in Bosun, Claude, or a commit by hand.

![A ticket opened next to the board, with its dependency, target and acceptance criteria](docs/images/ticket.jpg)

## The ticket format

A ticket is a Markdown file in `backlog/`:

```markdown
---
id: APP-12
title: Show shipping costs before the last step
status: open
severity: high
target: Shop
blocked_by: [APP-9]
---

## Problem
Customers see the shipping costs only on the last page.
```

Only `id` and `status` matter for the board. The other fields are optional.

`backlog/board.yml` defines the columns. Without it, Bosun uses seven standard columns.

```yaml
columns:
  - { status: open, title: Open, symbol: circle, color: green }
  - { status: review, title: Review, symbol: eye, color: purple }
  - { status: done, title: Done, color: gray }
done: { status: done, folder: done }   # folder is optional
trash: { folder: trash }               # optional
transitions: any
```

"File › Set Up Backlog…" creates all of this in a repo, together with working rules and three commands for Claude Code: `/backlog`, `/ticket-new` and `/ticket`.

## What it does to your repo

Bosun works on real repos, so it is careful with them:

- It only changes frontmatter lines, never the text of a ticket.
- If a file has changed since Bosun read it, Bosun reloads instead of overwriting.
- It commits only the files it changed. Anything else you have staged stays as it is.
- It pushes on its own only if every waiting commit is from Bosun. If your own commits are waiting too, nothing goes out until you push.
- It never uses force, reset or stash and never switches branches.
- It never deletes a ticket. The trash is a folder in your repo.

## Privacy

Bosun collects nothing. It talks to your own Git remote through the `git` on your Mac, and to GitHub to look for updates: when you click "Check for Updates…", and once a day if you allow it. To show what Claude is working on, it looks at when the session files in `~/.claude/projects/` were last written. You can turn that off in the settings.

## Build it yourself

You need Xcode 27 or later. No Apple account is required.

```bash
git clone https://github.com/maxsteinwender/bosun.git
cd bosun
scripts/install.sh
```

This builds a release version and puts it into `~/Applications`. To work on the code, open `Bosun/Bosun.xcodeproj`. Run the tests with ⌘U.

| Folder in `Bosun/Bosun/` | What is in it |
|---|---|
| `Model` | Tickets, columns, filters, sync rules. No UI, no files |
| `Parsing` | Frontmatter and `board.yml`, including a fallback for broken YAML |
| `FileSystem` | Finding repos, watching folders, reading history from Git |
| `Writing` | Changing files, committing, pushing, creating tickets and backlogs |
| `Store` | The state of the board and the project list |
| `Views` | SwiftUI, each view with previews |

The app is written in Swift 6 and SwiftUI. It has two dependencies: [Yams](https://github.com/jpsim/Yams) for reading YAML and [Sparkle](https://sparkle-project.org) for updates.

## About

Designed and built by [Max Steinwender](https://maxsteinwender.com), AI product builder and designer from Graz, Austria.

Found a bug or missing something? [Open an issue](https://github.com/maxsteinwender/bosun/issues). Want to help? Read [CONTRIBUTING](CONTRIBUTING.md) first.

[MIT License](LICENSE). GitHub and GitLab are trademarks of their owners. Bosun is not affiliated with GitHub, GitLab or Anthropic.
