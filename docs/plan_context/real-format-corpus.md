# Real-format fixture corpus

Add at least one TIFF strip and one GIF frame produced by independent format tooling, with provenance, source hashes, compressed bytes, and independently established decoded bytes. The fixtures complement the hand-authored known-answer vectors and the existing qpdf-oracle PDF stream.

The decoder under test must not generate either side of its own oracle. Fixture generation is outside the normal test run; committed fixtures keep `./test` deterministic and network-free.
