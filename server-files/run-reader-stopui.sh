#!/bin/sh
# KUAL entry point: the reader with the Amazon UI job stopped. No framework means no radio and no
# DHCP lease: the launcher and the app rebuild both, and the panel is wiped with fjclear on exit.
# Kept as the fallback for the case where the framework does not let go of the panel.
exec sh /mnt/us/extensions/umr/bin/run-umr.sh reader-stopui
