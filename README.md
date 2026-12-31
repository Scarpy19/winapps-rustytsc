# WinApps with rustytsc

Use [rustytsc](https://github.com/HLalumiere/rustytsc), a native Wayland RDP client, in place of
FreeRDP in an unmodified [WinApps](https://github.com/winapps-org/winapps). WinApps speaks
FreeRDP's options; the script `freerdp-rustytsc` translates them.

This is not part of either project.

## Needs

- Wayland. On X11, stay with FreeRDP.
- WinApps set up as its own guide says, with FreeRDP: Windows first, then its `setup.sh`.
- rustytsc 1.10.0 or later, as a package. On Ubuntu 24.04 and 26.04, Debian 13, systems made from them, and Fedora, `setup.sh` here installs it if there is a package for your version; elsewhere, install it first from its [releases](https://github.com/HLalumiere/rustytsc/releases). The Flatpak and the AppImage aren't found.

## Set up

Close the Windows programs, then:

```bash
git clone https://github.com/Scarpy19/winapps-rustytsc.git
cd winapps-rustytsc
./setup.sh
```

It shows what it will change and asks before it does. It:

- installs rustytsc, if it is missing or too old. It asks which way:
  - from rustytsc's [package repository](https://hlalumiere.github.io/rustytsc/), which it adds to your system, so that new versions come with your other updates;
  - or, if you say no, only the package from the latest release, whose SHA-256 it checks. Later versions are then yours to install;
- puts the translator in `~/.local/bin`;
- sets `FREERDP_COMMAND` and empties `RDP_PASS` in `~/.config/winapps/winapps.conf`;
- gives the programs their own icons in the dock: in each launcher, the `StartupWMClass` line it had becomes a comment, and rustytsc's goes below it. It uses `sudo` for the launchers in `/usr/share/applications`, which every user of the computer shares, and adds or removes none.

Then open a program. rustytsc asks for the password, and can remember it.

Run it again after a `git pull`, or after WinApps' `setup.sh`, which writes the launchers anew.

`./setup.sh --undo` goes back to FreeRDP. For that, your `winapps.conf` from before is kept next to it as `winapps.conf.before-rustytsc`, readable only by you, with the password if it had one. If it had none, set `RDP_PASS` again yourself.

## Keyboard and RemoteApp (rustytsc 1.12.0 or later)

Append the options you want to the existing lines in `~/.config/winapps/winapps.conf`.
For example, for a Spanish keyboard on both the desktop and individual programs,
and unmarked windows for programs only:

```bash
RDP_FLAGS="/cert:tofu /sound +home-drive /kbd:layout:1034 /kbd:unicode"
RDP_FLAGS_NON_WINDOWS="--plain-windows"
```

- `/kbd:layout:1034` requests a Windows layout. `/kbd:1034` and `/kbd:layout:0x040a`
  are equivalent. Use a decimal ID or prefix hexadecimal with `0x`. The default
  (`0`) keeps the remote account's layout.
- `/kbd:unicode` (also `--local-text`) uses rustytsc's local text mode. It sends
  printable characters as Unicode, composing dead keys and Compose sequences locally.
  Shortcuts, navigation and space still use key positions. By default Windows
  interprets the keys. You can combine both options as `/kbd:layout:1034,unicode`.
- `--plain-windows` hides the blue outline and the account and computer label.
  By default these help distinguish remote windows, including password prompts,
  from local ones. This option leaves the full desktop's title alone.
- `--remoteapp-restore=repeat` (default) repeats the original launches, **including
  files and commands**, if a reconnect starts a new session. `programs` reopens
  each confirmed executable once without arguments, skipping aliases and unidentified
  programs. `never` starts only newly requested programs. Rejoining an existing
  session leaves its programs alone.

The last two options apply only to RemoteApp. Use `RDP_FLAGS_WINDOWS` for desktop-only
keyboard settings. Without new settings the minimum remains 1.10.0. If a requested
setting needs 1.12.0, `setup.sh` checks for it and the translator stops with a
message if the client is too old or its version cannot be determined.
Remove translator-specific options before switching back to FreeRDP.

## Good to know

- An option in `RDP_FLAGS` that the script doesn't know stops the launch, and a notification names it.
- Programs with matching connection settings can share one Windows session. Keep
  keyboard, window and restore options consistent across programs. Close them before
  changing settings; rustytsc can warn about a different session.
- rustytsc 1.12+ handles AltGr+Tab in RemoteApp and waits up to 20 seconds for
  an empty RemoteApp session to end when opening the desktop. With windows still
  open, Windows may ask whether to allow the desktop connection.
- WinApps checks the RDP host and port directly before launching the client.
  The translator uses an RDP file and leaves session management to rustytsc.
  It doesn't configure SSH tunnels, VNC or SPICE.
- Used with Office on GNOME, with WinApps' Docker backend. Not tested: Podman, libvirt, and running WinApps' own `setup.sh` with rustytsc.

## Tests

Run `bash tests/translator.sh` with Bash and GNU coreutils. To check the generated
connections with a real rustytsc 1.12+ installation too, run
`SESSION_CHECK=rustytsc-session bash tests/translator.sh`. Both runs are offline.

Written with the help of Claude Code. MIT license.
