# AgentDock

A floating icon that opens a window listing the Claude Code sessions running on this Mac, refreshed every 5 seconds.

    swift run -c release AgentDock    # start; click the icon to show or hide (clicking elsewhere hides it), right-click it to quit
    ./install.sh                        # install and start at every login (rerun after changes)
    ./install.sh uninstall              # remove it
    ./test.sh                           # unit tests

When an agent is waiting on you (or the list cannot be read) the icon turns amber and shakes every few seconds.

Click a row to jump to that session: the exact session in Claude desktop, the exact tab in iTerm, or the app window elsewhere.

Hover over an idle agent and click × to hide it. "N hidden · show" lists hidden agents dimmed (use ↩ to put one back) and "collapse" tucks them away again. The session keeps running and reappears if it starts working or waits on you.

Set `CLAUDE_BIN` if `claude` is not at `~/.local/bin/claude`.
