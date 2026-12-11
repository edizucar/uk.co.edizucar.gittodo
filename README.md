# uk.co.edizucar.gittodo
Vibe coded todo widget for KDE Plasma that syncs over git


# Git Todo (`uk.co.edizucar.gittodo`)

A lightweight KDE Plasma 6 widget for managing todo lists backed by a local `todos.json` file and synced across desktops via Git.

## Features

- Add, check off, and delete todo items directly from your desktop or panel.
- Switch between multiple todo lists via a dropdown (or remove a list from the widget without deleting its files on disk).
- Create a new Git-initialized todo directory or import an existing Git repository.
- One-click **Sync** (`git commit`, `git pull --rebase --autostash`, and `git push`) using your system's existing Git user and credentials.

## Requirements

- KDE Plasma 6 (`kpackagetool6`)
- `git` (with `user.name`, `user.email`, and non-interactive SSH/credential authentication configured for remote sync)

## Installation

1. Clone this repository and ensure the helper script is executable:

```bash
git clone https://github.com/&lt;your-username&gt;/plasma-git-todo.git
cd plasma-git-todo
chmod +x contents/code/git-todo.sh
```

2. Install the widget using `kpackagetool6` (assuming `metadata.json` and `contents/` are at the repository root):

<pre><code>kpackagetool6 -t Plasma/Applet -i .</code></pre>

To update an existing installation after pulling changes:

```bash
kpackagetool6 -t Plasma/Applet -u .
```

To uninstall:

```bash
kpackagetool6 -t Plasma/Applet -r uk.co.edizucar.gittodo
```

## Usage

1. Right-click your KDE desktop or panel, select **Add Widgets…**, search for **Git Todo**, and add it (or test standalone via `plasmawindowed uk.co.edizucar.gittodo`).
2. Click **Create/Import**, enter or browse to a folder, and choose **Create** (initializes a new Git repo and `todos.json`) or **Import** (connects an existing Git repository).
3. If you created a new local repo and want multi-desktop sync, add a Git remote in that folder:

```bash
cd /path/to/your/todo-repo
git remote add origin &lt;your-git-remote-url&gt;
git push -u origin main
```bash

4. Click **Sync** in the widget whenever you want to pull remote changes and push local updates.

## Data Storage

- **Tasks (`todos.json`):** Stored inside each todo list's configured Git repository folder.
- **Widget list registry (`lists.json`):** Stored in `~/.local/share/uk.co.edizucar.gittodo/lists.json`.
