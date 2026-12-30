# Plasma Widget Lock

Right-click any widget on your KDE Plasma 6 desktop and choose **Lock Position**.
That widget can no longer be dragged or resized, not by press-and-hold and not
in Edit Mode. Every other widget stays movable, and nothing else about the
locked widget changes: its own right-click entries, Configure, Remove, clicking
and typing into it all work as before. Choose **Unlock Position** to free it again.

While the desktop is in Edit Mode, locked widgets show a small lock badge.

Locked widgets also stay put across reboots. Plasma rearranges the desktop at
login, and another widget growing or a screen size that is briefly wrong can
push a widget somewhere else. Widget Lock remembers where each locked widget
was when you locked it (per screen resolution) and puts it back once the
desktop has settled, nudging any unlocked widget that took its place to the
nearest free spot.

To see what happened to a locked widget, check the plasmashell log:

```sh
journalctl --user -b -u plasma-plasmashell | grep WidgetLock
```

Every widget logs a "Widget Lock loaded" line when plasmashell starts, so if
that search prints nothing at all, the lock isn't installed (run
`widget-lock status`). After that it records each lock and unlock, screen
layout changes (including screens sleeping and waking), when a locked widget
was found off its spot and whether it was put back, and when a spot is pinned
for a new resolution.

## Turning it on and off

Open **System Settings > Window Management > KWin Scripts** and tick or untick
**Widget Lock**, then press Apply.

- **On** (the default): the Lock/Unlock entry is in widget menus and locked
  widgets stay put.
- **Off**: the menu entry is hidden and every widget can be moved again. Which
  widgets you had locked is remembered, so switching back on re-locks them.

The switch takes effect straight away and is remembered across reboots.

## Install (CachyOS / Arch, Plasma 6)

```sh
git clone https://github.com/flesheatingbug/Plasma-Widget-Lock.git plasma-widget-lock
cd plasma-widget-lock
./widget-lock install
```

No root needed. `install` copies the files into `~/.local/share/plasma-widget-lock/`,
adds `widget-lock` to `~/.local/bin/`, builds the desktop override, installs the
**Widget Lock** KWin script (the on/off switch), and restarts plasmashell (your
windows stay open).

Other commands:

```sh
widget-lock status      # what is installed, and whether it's up to date
widget-lock sync        # rebuild after a Plasma update (also runs at every login)
widget-lock uninstall   # remove everything and restart plasmashell
```

## Why isn't it only a KWin script?

KWin scripts only see windows. Desktop widgets live inside plasmashell, and
their right-click menu is built by the desktop containment, so a KWin script
can't add a menu entry or stop a widget from moving. The locking itself is
done in the desktop (below). The **Widget Lock** KWin script is just the
switch: when KWin loads or unloads it, it tells plasmashell over D-Bus to turn
locking on or off. Plasmashell also reads the switch's saved state from
`kwinrc` when it starts and whenever you right-click a widget, so it is
correct after a reboot whichever of the two starts first.

## How it works

Plasma loads a plasmoid package from `~/.local/share/plasma/plasmoids/` in
preference to the system copy. `widget-lock` copies the stock desktop
containment (`org.kde.desktopcontainment`) there and makes two small additions:

1. `contents/ui/main.qml` gets one line inside the per-widget container:
   `WidgetLock { container: appletContainer }`.
2. `contents/config/main.xml` gets a `lockedWidgets` setting (a list of widget ids)
   and a `lockActive` setting (the on/off switch).

`qml/WidgetLock.qml` does the rest. For each widget it adds a Lock/Unlock action
to that widget's own right-click actions (and re-adds it right before every menu
opens, in case the widget rebuilt its list). When a widget is locked it sets the
container's `editModeCondition` to `Locked`, which is the same switch Plasma uses
when you lock all widgets at once, but for that one container only. Unlocking
restores Plasma's own rule.

Lock state is saved in the desktop's config, so it survives restarts.

### Plasma updates

The override is always rebuilt from the system files, never shipped as a fixed
copy. A small hook in `~/.config/plasma-workspace/env/` runs `widget-lock sync`
at every login, before plasmashell starts, so after a Plasma update you get the
new desktop code with the lock added back. If a future Plasma version changes the
files so much that the two additions no longer fit, `sync` removes the override
and you get the normal desktop back (without locking) instead of a broken one.

After updating Plasma without logging out, run `widget-lock sync` and restart
plasmashell (`systemctl --user restart plasma-plasmashell`).

## Tests

```sh
pip install PySide6-Essentials
python3 tests/run_tests.py
```

This runs `WidgetLock.qml` against stand-ins for the Plasma types it touches
(menu entry added once and kept, per-widget lock state, edit-mode switch and
restore, config pruning, and the on/off switch). The install script has been checked against the stock
desktop files from Plasma 6.0, 6.3 and current master. It has not been run
inside a live Plasma session yet.

## License

GPL-2.0-or-later, same as the Plasma desktop containment it extends.
