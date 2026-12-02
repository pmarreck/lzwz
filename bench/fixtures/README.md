# Benchmark fixture provenance

`sparkpost_pdf.hex` is the 1,585-byte LZWDecode stream from object 17 of
`sparkpost-invoice-INV00660896.pdf`, represented as lowercase hexadecimal.
It decodes under PDF `EarlyChange=1` to 45,312 bytes. qpdf independently
produced the decoded bytes whose SHA-256 is
`ae214578dabef2613e19c6526e946cce6576efe7af1bdd0cb2cb8dd73bd859d0`.

The same external-oracle vector is exercised by `tests/pdf_test.zig`. The
benchmark parses this committed fixture before timing, and validates its output
length and SHA-256 outside every timed region.
