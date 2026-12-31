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

## Good to know

- An option in `RDP_FLAGS` that the script doesn't know stops the launch, and a notification names it.
- Programs share one Windows session, so opening Excel doesn't disconnect Word.
- Used with Office on GNOME, with WinApps' Docker backend. Not tested: Podman, libvirt, and running WinApps' own `setup.sh` with rustytsc.

Written with the help of Claude Code. MIT license.
