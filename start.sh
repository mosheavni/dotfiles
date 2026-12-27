#!/bin/bash

# launchd skips agents at login when this folder is itself a symlink, so keep stow from folding it
mkdir -p ~/Library/LaunchAgents

# loop directories
for dir in */; do
  stow -Rv "$dir"
done
