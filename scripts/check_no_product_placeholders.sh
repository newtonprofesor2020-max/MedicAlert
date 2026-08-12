#!/usr/bin/env sh
set -eu
if grep -RIn "TODO\|FIXME" backend apps database docker scripts tests --exclude-dir=.dart_tool --exclude-dir=build; then
  echo "Placeholders found" >&2
  exit 1
fi
