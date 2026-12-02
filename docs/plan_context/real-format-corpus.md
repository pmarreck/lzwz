# Real-format fixture corpus

The corpus now includes a TIFF 6.0 strip produced by libtiff `tiffcp` and a large-code GIF image-data stream from zigimg's independently licensed decoder corpus. `tests/fixtures/real/README.md` records source revisions and hashes, exact payload extraction, tool versions, compressed hashes, decoded lengths, decoded-byte hashes, and GIF fixture licensing.

libtiff 4.7.2 and giflib 6.1.3 independently established the decoded bytes. The decoder under test generated neither side of either oracle. The normal suite consumes committed hexadecimal streams and fixed SHA-256 values, keeping `./test` deterministic and network-free.
