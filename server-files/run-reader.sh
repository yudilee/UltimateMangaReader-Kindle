#!/bin/sh
# KUAL entry point: the reader with the Amazon UI kept up - the recommended mode, and the one
# KOReader uses: the status bar is disabled, the services that would draw are stopped, the framework
# (and with it the network, powerd and lipc) stays alive.
exec sh /mnt/us/extensions/umr/bin/run-umr.sh reader
