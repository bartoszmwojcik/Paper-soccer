#!/bin/bash
# Builds l5match on prodesk1 from ~/e48/s08/{new,old} (rsynced trees of main
# and 9ecd7cc). The old tree is copied to oldlib/ with the package renamed and
# only its library stanza kept; its sources are not touched.
set -euo pipefail
export PATH=/home/bartek/.ghcup/bin:$PATH
S=~/e48/s08
rm -rf $S/oldlib && mkdir -p $S/oldlib
cp -a $S/old/src $S/old/LICENSE $S/old/README.md $S/old/CHANGELOG.md $S/oldlib/
# header up to the end of the library stanza; name -> paper-soccer-old
awk '/^(executable|test-suite|benchmark) /{exit} {print}' $S/old/paper-soccer.cabal \
  | sed 's/^name: *paper-soccer$/name:               paper-soccer-old/' > $S/oldlib/paper-soccer-old.cabal
diff -r $S/old/src $S/oldlib/src
mkdir -p $S/match && cp -a $S/new/.ai/specs/research/2026-12-16-faster-l5-release/match/{cabal.project,referee} $S/match/
cd $S/match && cabal build -j2 exe:l5match
cp "$(cabal list-bin exe:l5match)" $S/match/l5match
sha256sum $S/match/l5match
