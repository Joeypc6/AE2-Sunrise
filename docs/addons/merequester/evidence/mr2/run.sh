#!/bin/bash
# The command behind this evidence; the driver is tests/addons/merequester/ingame.sh at the commit named in ingame.log.
cd "$(dirname "$0")/../../../../.." || exit 2
WORLD=AE2TestMR2 EVIDENCE=${EVIDENCE:-target/evidence/mr2} EVIDENCE_NAME=mr2 exec tests/ingame.sh tests/addons/merequester/ingame.sh
