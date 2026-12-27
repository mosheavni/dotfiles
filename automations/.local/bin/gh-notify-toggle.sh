#!/bin/bash
# Turn the GitHub notifications agent off or on. The state survives reboots.

DOMAIN="gui/$(id -u)"
LABEL=com.mosheavni.ghnotify

if launchctl print "$DOMAIN/$LABEL" >/dev/null 2>&1; then
  # bootout alone lasts only until the next login
  launchctl disable "$DOMAIN/$LABEL"
  launchctl bootout "$DOMAIN/$LABEL" && echo "ghnotify off"
else
  launchctl enable "$DOMAIN/$LABEL"
  launchctl bootstrap "$DOMAIN" ~/Library/LaunchAgents/"$LABEL".plist && echo "ghnotify on"
fi
