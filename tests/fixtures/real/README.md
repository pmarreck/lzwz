# Real-format LZW fixture provenance

These are compressed payloads extracted from complete container fixtures. The
normal test run consumes only these committed hexadecimal streams and the
independent decoded-byte digests below. It never invokes the extraction tools.

## TIFF 6.0 strip

- Source: `tiffz/tests/fixtures/predictor/predictor1_lzw.tif` at tiffz commit
  `57fa533c239acdb52d882a8b9c1568ad45e58d86`.
- Source SHA-256: `6a31d16edc5ce781a1cb764aed3b30204cef473737f379222d0f3429649b68ea`.
- Origin: a deterministic 32×32 RGB plasma seed encoded by libtiff `tiffcp
  -c lzw:2`; Predictor=1 is a no-op. The generating tiffz commit is
  `cb4ee6408f2f01fd1731f2587664bf624511f36b`.
- Extraction: classic little-endian TIFF tag 273 gives strip offset 8 and tag
  279 gives byte count 3,837. `dd bs=1 skip=8 count=3837` produced the stream.
- Compressed SHA-256: `99de09c3b104464c74a25193d883b245053fa3cebb15eaa864ee338a2d3bf881`.
- Oracle: libtiff 4.7.2 `tiffcp -c none` produced one 3,072-byte RGB strip.
  Its SHA-256 is `35f323fdad117a6aa11a008af50b1e7740759d9f76497ab83e051833dc9bd874`.

## GIF image data

- Source: `fixtures/gif/large-codes.gif` from
  [zigimg/test-suite](https://github.com/zigimg/test-suite) commit
  `24777a010243ca8bbad9095802d37431892eb8b4`.
- Source SHA-256: `ac54894ffebf8fd826e8adaf441bfe680c7345406da9193ee27d2a3a4cb2c6f0`.
- Origin: the test suite credits Robert Ancell's pygif corpus and licenses the
  GIF suite CC-BY-SA 4.0. This 100×100 image is specifically a large-code LZW
  decoder case.
- Extraction: the image's LZW minimum code size is 7. Concatenating its data
  sub-block payloads, excluding size bytes and the zero terminator, produced
  the 6,259-byte stream.
- Compressed SHA-256: `73e578a1f26fb6a4b5d64189202f5af72f69bd5715294a095c64e649a9dc9050`.
- Oracle: giflib 6.1.3 `giftext -r` produced 10,000 raster indices. Their
  SHA-256 is `1a8fa850a102e9b9f50119c3d26d3394a18f9b608ae64f6f13a18a3178ede1dc`.
