#!/bin/bash

# launchd skips agents at login when this folder is itself a symlink, so keep stow from folding it
mkdir -p ~/Library/LaunchAgents
# Hammerspoon writes its own files (Spoons) next to init.lua, so keep them out of the repository
mkdir -p ~/.hammerspoon

# loop directories
for dir in */; do
  stow -Rv "$dir"
done
