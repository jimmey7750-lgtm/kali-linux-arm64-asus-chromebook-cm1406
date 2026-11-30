#!/bin/sh
# Kali Tarkin shell notice (interactive shells only).
case "$-" in
  *i*) [ -x /usr/local/libexec/tarkin/shell-notice ] && /usr/local/libexec/tarkin/shell-notice 2>/dev/null ;;
esac
