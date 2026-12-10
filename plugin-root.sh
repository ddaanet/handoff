#!/usr/bin/env bash
# shellcheck shell=bash
# Sourced by dist.sh, dogfood.sh (for sync) and release.sh from their own
# directory, never run on its own. Holds the one reading of
# PLUGIN_DEV_PLUGIN_ROOT.

# plugin_root_sub: set the global `sub` to the plugin's directory relative to
# the repo root, "" for the repo root itself: the variable defaults to `.`, a
# trailing / is stripped and `.` becomes empty.
plugin_root_sub() {
    sub="${PLUGIN_DEV_PLUGIN_ROOT:-.}"
    sub="${sub%/}"
    [ "$sub" != "." ] || sub=""
}
