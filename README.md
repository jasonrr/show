# Show

The show tool lets an agent draw charts, tables, diagrams, pictures and diffs in a pane beside its session in the Herdr desktop app, and ask a choice or confirm question in a floating window. The agent sends a view (JSON made of blocks); `show/show.mjs` builds a themed web page from it and opens it in a `terminal-browser` pane.

```mermaid
flowchart LR
  session[Agent session]
  show[show.mjs]
  page[Page]
  pane[terminal-browser<br/>pane]
  picker[Picker<br/>fzf]
  mod[Herdr mod<br/>show]
  session -->|tool call| show
  show --> page
  page --> pane
  show -->|choice block| picker
  picker -->|answer| session
  mod -->|theme| page
  mod -->|window| picker
```

The tool is `mcp__show__show` in Claude Code (`hooks/show.js`) and `show` in omp and pi (`pi/extensions/show.ts`). Both only act inside the Herdr desktop app. The picker types the pick into the agent's terminal with `hc send` (function `pick` in `show/show.mjs`); [issue #1](https://github.com/jasonrr/show/issues/1) is open to change that.

The Herdr mod `herdr/mods/show` writes Herdr's theme colours where the tool reads them, opens each page terminal as a floating window, and draws the header of a window that shows another machine's page.

## Blocks

| Block | What it draws |
|---|---|
| `markdown` | Text. |
| `stats` | One to eight tiles with a label, a value and an optional sparkline. |
| `table` | Columns and rows, or the output of a command that is run again every `every` seconds. |
| `chart` | A `line`, `area`, `bar` or `donut` chart from the same data as a table. |
| `flow` | A flow diagram from nodes and edges. |
| `sequence` | A sequence diagram from actors and messages. |
| `mermaid` | A Mermaid diagram from its text. |
| `image` | A picture from an absolute path or an http(s) URL. |
| `compare` | Two pictures, before and after. |
| `diff` | A patch, or the diff of a repository against a base ref. |
| `log` | The last lines of a command, run again every `every` seconds. |
| `choice` | A question with two or more options, each with an optional preview. The answer goes to the agent. |
| `confirm` | A summary with Confirm and Cancel. The answer goes to the agent. |

A view with a block that has a command asks the person before the command runs.

`show/blocks.mjs` checks every view before anything opens and names the field that is wrong.

## Requirements

- The Herdr desktop app, with the `hc` and `herdr-app` commands.
- Node 22.7 or later.
- `terminal-browser`, which shows the page.
- `fzf` for `choice` and `confirm`. Without it the question is listed in the terminal and answered by number.
- A network connection: the page loads marked, Mermaid, Chart.js and diff2html from `cdn.jsdelivr.net` (`show/page.mjs`).

## Install

```sh
git clone https://github.com/jasonrr/show ~/.local/share/show
bash ~/.local/share/show/install.sh
```

The script adds the plugin for each of `claude`, `omp` and `pi` that is on the PATH, and links `herdr/mods/show` into Herdr when the desktop app is installed. The link points into the checkout, so keep the checkout. It is safe to run again. A plugin that is already installed is not updated by a second run; new sessions load an installed plugin.

| Option | What it adds |
|---|---|
| `--watch` | Pages from other machines open in local windows (see below). |
| `--openmausbot` | The OpenMausBot skill, linked into `~/.claude/skills/show`. |

To install or update one part by hand:

| Agent | Install | Update |
|---|---|---|
| Claude Code | `claude plugin marketplace add jasonrr/show`<br/>`claude plugin install show@show` | `claude plugin marketplace update show`<br/>`claude plugin update show@show` |
| omp | `omp plugin marketplace add jasonrr/show`<br/>`omp plugin install show@show` | `omp plugin marketplace update show`<br/>`omp plugin upgrade show@show` |
| pi | `pi install git:github.com/jasonrr/show` | `pi update git:github.com/jasonrr/show` |

### Move from forge

This tool was part of [jasonrr/forge](https://github.com/jasonrr/forge). Each run of `install.sh` also moves an old install:

- It removes the mod link `forge-show` and the skill link `~/.claude/skills/forge-show` when each points into a forge checkout. If the skill link was there, it links the new skill.
- It stops the old watcher, `forge-show-watch`, and starts the new one if the old one was turned on.
- It moves `~/.cache/forge/show` to `~/.cache/show` when the new folder does not exist.

It never deletes a real file or folder. Close open show panes first: a pane that the old copy opened stops updating when its folder moves. Update forge to a version without its own copy too. While both are installed, Claude Code has two show tools, and pi reports that the tool `show` conflicts.

## On another machine

A page served on another machine opens on the machine that runs `show.mjs watch`, in a local floating window with a header. Run `install.sh --watch` on the machine you sit at. It writes `~/.cache/show/watch-on` and starts the watcher; each session start starts it again if it stopped. The other machine needs this version of the tool too, because the watcher reads the page from `~/.cache/show` there.

To turn it off: `rm ~/.cache/show/watch-on; hc kill show-watch`.

## In OpenMausBot

`show.mjs page <file>` writes the same page as a folder (`.show/<pane>/`) and calls nothing from Herdr. The skill `openmausbot/show/` tells an OpenMausBot bot to run its `page.mjs`, which does the same, and to show the folder with its `show_html` tool. `install.sh --openmausbot` links the skill into `~/.claude/skills`.

## Test

```sh
node --test show/*.test.mjs
node --experimental-strip-types --no-warnings --test pi/extensions/*.test.mjs
bash install.test.sh
```

## Links

- [`AGENTS.md`](AGENTS.md): rules for agents that change the tool
- [`show/THIRD_PARTY_NOTICES.md`](show/THIRD_PARTY_NOTICES.md): the page is adapted from cockpit
