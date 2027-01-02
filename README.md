# irori-claude-usage

A plugin for [irori](https://github.com/SeitaHigashi/irori) that shows how much of your Claude
Pro / Max usage limits is left: the **5-hour window** and the **weekly window**, the same numbers
as Claude Code's `/usage`.

- **Right island:** a small ring and the percent left of the 5-hour window (or the weekly one, or
  both). It turns red at or below 20% (adjustable). A click opens the panel.
- **Panel:** each window's percent left, a bar and when it resets; plan, last update and a refresh
  button. The gear opens its page in irori Settings (irori 0.20 or later), which chooses what the island shows and the warning level.

Needs irori 0.41 or later (panel sizes on the widget grid).

## Requirements

[Claude Code](https://code.claude.com), logged in with a Claude subscription on the same machine.
The plugin reads its login from `~/.claude/.credentials.json` (or `$CLAUDE_CONFIG_DIR`).

The plugin never refreshes the token itself or stores it elsewhere: a refresh rotates the refresh
token, and a write racing Claude Code's own could log it out. When the token has expired (it lasts
about 8 hours), the plugin runs `claude auth status --text` once, so Claude Code renews the login with its own
locks, and reads the file again. `claude` is looked up in a login shell's `PATH` and `~/.local/bin`.
If that doesn't help (no `claude`, or it couldn't renew), the panel asks you to start Claude Code once.

The numbers come from `api.anthropic.com/api/oauth/usage`, the endpoint behind `/usage`. It is not a
public API and may change; the panel then says it couldn't read the usage.

## AI tools

With irori's AI tool registry (irori 0.7+), the plugin offers one tool to an AI (irori-agent, or any MCP client when
irori's MCP server is on). It only reads, so it runs without asking (Settings › AI tools).

| Tool | Does |
|---|---|
| `claude-usage.get` | Percent left of the 5-hour and weekly limits, and when each resets |

It answers from the panel's last read when that is under a minute old, otherwise it reads once, the same way the
panel does (renewing an expired login through `claude auth status --text`).

## Power

Nothing runs while the island is hidden. The usage is read when the element comes on screen (at most
every 5 minutes), when the panel opens (at most every 60 seconds) and when you press refresh. `claude`
only starts when the token has expired, at most every 10 minutes (or when you press refresh).

## Install

```sh
git clone https://github.com/SeitaHigashi/irori-claude-usage ~/.config/irori/plugins/claude-usage
```

The folder must be named `claude-usage` (the plugin id). Then in irori: **Settings › Plugins › Rescan**,
and switch **Claude usage** on.

### With Nix

The flake exports the plugin as `packages.<system>.default`, for irori's home-manager module:

```nix
{
  inputs.irori.url = "github:SeitaHigashi/irori";
  # This is a SHA-256 git repository, which Nix's github: and git+ fetchers can't lock yet:
  # pin a commit tarball (replace <commit> with a commit of main).
  inputs.irori-claude-usage = {
    url = "https://github.com/SeitaHigashi/irori-claude-usage/archive/<commit>.tar.gz";
    inputs.irori.follows = "irori";
  };
  # in your home-manager configuration:
  imports = [ inputs.irori.homeManagerModules.default ];
  programs.irori.plugins = [ inputs.irori-claude-usage.packages.${pkgs.system}.default ];
}
```

It still starts off: switch it on in Settings › Plugins.

## Develop

```sh
nix develop path:.        # path:. works around Nix's libgit2 not opening a SHA-256 repository
qsdev up                  # VM with this checkout at ~/.config/irori/plugins/claude-usage
qsdev enable claude-usage # first boot / fresh guest disk
qsdev reload              # after editing QML (9p does not forward inotify)
plugin-lint               # irori's plugin components check + qmllint syntax check
```

`claude` itself is not installed in the VM: copy `~/.claude/.credentials.json` into the guest or test the UI states.

## License

MIT
