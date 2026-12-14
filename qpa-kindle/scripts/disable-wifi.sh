#!/bin/sh
# Kindle: the Amazon framework owns the radio, we only flip its property.
lipc-set-prop com.lab126.cmd wirelessEnable 0 2>/dev/null || lipc-set-prop com.lab126.wifid enable 0 2>/dev/null
exit 0
