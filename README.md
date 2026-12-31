# Claude Code tab state

A [Claude Code](https://code.claude.com/docs/en/overview) plugin that says what each session is doing, so a terminal can show it on the tab and another program can read it. Linux, and only bash and coreutils: it runs where the session runs, also on a server you reach over ssh.

![A WezTerm tab bar. One Claude Code tab goes from a hammer to a question mark, a speech bubble, an hourglass and a lightning bolt as its state changes, then five more tabs each show one of them](tabs.gif)

These are made-up sessions in WezTerm with the config of [roest1/dotfiles](https://github.com/roest1/dotfiles/tree/main/wezterm). The plugin sends the state. The icons, colors and font are the terminal's: see [Show it](#show-it).

| State | Means | From |
| --- | --- | --- |
| `asking` | Claude asked you a multiple-choice question | `PreToolUse` of `AskUserQuestion` |
| `waiting` | it needs your permission, or an MCP server needs an answer | `PermissionRequest`, `Notification` |
| `complete` | the turn is over: finished, stopped with Esc, or failed | `Stop`, `Interrupt`, `StopFailure` |
| `background` | the turn is over, and something it started still runs, a dev server too | `Stop` with `background_tasks` |
| empty | you sent a prompt, or answered the question | `UserPromptSubmit`, `PostToolUse` of `AskUserQuestion` |

## Install

Needs Claude Code 2.1.335 or later, for the [`Interrupt`](https://code.claude.com/docs/en/hooks#interrupt) event.

```sh
claude plugin marketplace add roest1/claude-tab-state
claude plugin install tab-state@roest1
```

On each machine that runs sessions. Sessions that are open get it after `/reload-plugins`. To try it once from a clone: `claude --plugin-dir path/to/claude-tab-state`.

A program that starts Claude Code can bring its own copy that way. Claude Code then runs that one [in place of the installed one](https://code.claude.com/docs/en/plugins/loading#name-conflicts), not both, because they have the same name.

## Show it

**In WezTerm**, the state is the [user var](https://wezterm.org/config/lua/pane/get_user_vars.html) `agent_state` of the pane. It is sent through the terminal itself, so it arrives over ssh and through a WezTerm mux server. This is a whole `~/.config/wezterm/wezterm.lua`, or take the middle of it for yours:

```lua
local wezterm = require("wezterm")
local config = wezterm.config_builder()

local ICONS = { asking = "❔", waiting = "💬", background = "⏳", complete = "⚡" }

wezterm.on("format-tab-title", function(tab)
	local pane = tab.active_pane
	local title = tab.tab_title ~= "" and tab.tab_title or pane.title
	local icon = ICONS[pane.user_vars.agent_state]
	-- Claude Code turns one of these in its title while it works, and that is newer than any hook.
	for _, turn in ipairs({ "◐", "◑", "◒", "◓" }) do
		if pane.title:find(turn, 1, true) then
			icon = "🔨"
		end
	end
	return (" %s %s "):format(icon or "", title)
end)

return config
```

![The same five tabs in WezTerm's default look, each with its icon before the title](by-hand.png)

The one in the clip has colors, shorter titles and its own fonts. It comes with [roest1/dotfiles](https://github.com/roest1/dotfiles/tree/main/wezterm):

![The five tabs with that config: colored titles in a wide italic font](dotfiles.png)

**In another program**, read `$XDG_RUNTIME_DIR/claude-tab-state/<session id>`. It holds the word and nothing else, its modification time is when that began, and it is replaced whole. The files are gone once you log out, or after a reboot where [lingering](https://www.freedesktop.org/software/systemd/man/latest/loginctl.html#enable-linger%20USER%E2%80%A6) is on.

**While Claude works, let that win over the state.** No event says that you approved a permission prompt, so `waiting` stays until the turn ends. Claude Code turns `◐◓◑◒` in its title while it works, and `claude agents --json` says `busy`.

## What it does not do

- **A turn stopped by sending a queued message with Ctrl+Enter** has [no event](https://code.claude.com/docs/en/hooks#interrupt), but the message that stopped it starts the next turn.
- **Esc while a background task runs** gives `complete`, because `Interrupt` does not say what still runs.
- **A terminal that connects later** to a pane it was not showing, as a WezTerm window does to a mux server, gets the state at the next change. The file has it all along.
- **tmux** does not pass the user var on. The file works there.

## Check it

```sh
./test.sh
```

Made-up events, no login. Each case below was also seen in a real session (2.1.358, 2026-12-30): a question and Esc, a permission prompt and Esc, one approved, Esc in the middle of an answer, a background task until it reported back, an API error, a resumed session, and a `claude -p` run by Claude, which leaves the outer session's tab alone.
