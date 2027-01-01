# albumen-corpus

A test photo corpus for [Albumen](https://github.com/albumen-rs/albumen): a
manifest of photographs used for benchmarks, round-trip tests, and fuzzing
seeds.

**Pre-alpha. Experimental format. Always keep your original files.**

## Rules

1. **Only permissively licensed or self-owned photos are allowed.** Acceptable
   licenses are CC0, CC-BY (with attribution recorded), MIT, Apache-2.0, BSD,
   or a photo you took and have the right to contribute. No "all rights
   reserved", no "found on the internet", no NC or ND variants.
2. **GPS and personal data must be stripped before hashing.** Remove location
   metadata (GPS coordinates), and do not include photos of identifiable
   people, documents, number plates, or home interiors unless you are the only
   person concerned and you are certain.
3. **Photos are not committed to this repository.** Only `manifest.csv` is
   tracked. Photos are downloaded by the scripts below into an ignored
   directory, so that no image can leak through Git history.
4. **The hash in the manifest is the contract.** A file whose BLAKE3 hash does
   not match the manifest is rejected and must not be used. If a source
   changes a file, add a new row instead of editing the old one.
5. **Every row must record where the file came from and under what license.**
   A row with an unknown source or license is not accepted.

## Manifest

`manifest.csv` has the header:

```
filename, source_url, license, author, blake3, size, format, notes
```

| Column       | Content                                                       |
| ------------ | ------------------------------------------------------------- |
| `filename`   | Name the file is saved as locally                             |
| `source_url` | Direct download URL                                           |
| `license`    | SPDX identifier, or `self-owned` for your own photo           |
| `author`     | Creator, for attribution                                      |
| `blake3`     | BLAKE3 hex hash of the stripped file, from `b3sum`            |
| `size`       | File size in bytes                                            |
| `format`     | Real format: `jpeg`, `png`, `heic`, `tiff`, ...               |
| `notes`      | Free text: progressive, bit depth, camera model               |

Fields may not contain commas or quotes. Empty lines and lines starting with
`#` are ignored.

## Contents

45 rows over 43 distinct photographs, about 230 MB fetched: 22 JPEG
(0.15–8.2 MB, with two recorded duplicates for dedupe benchmarks), 4 WebP,
14 PNG (0.3–21.9 MB: artwork scans, cutouts with an alpha channel, an SEM
image, and a file that carries camera EXIF inside the PNG), 3 TIFF (one a
37 MB scan) and 2 GIF. The photographs come from Wikimedia Commons:
public-domain NASA, NOAA and U.S. Fish & Wildlife imagery, CC0 and CC-BY
photographs of landscapes, flowers and insects, and public-domain and CC0
artwork scans. Camera JPEGs carry their make and model in `notes`.

Rule 2 (no GPS) is met by selection, not by stripping: a row is only added
when the file at its `source_url` carries no GPS metadata. The check runs
on every format, not only JPEG: a WebP from the first round carried GPS
coordinates in its EXIF chunk and was removed, which is why a row can leave
the manifest as well as join it. The fetch
scripts verify the manifest hash against the download, so a locally
stripped file could never be described by the same row as its unstripped
original.

## Fetching

Requires [`b3sum`](https://github.com/BLAKE3/BLAKE3) on `PATH`.

```sh
scripts/fetch-corpus.sh                    # into ./photos
scripts/fetch-corpus.ps1                   # Windows, into .\photos
```

Both scripts read the manifest, download each file, check its BLAKE3 hash
and size against the manifest, and keep only files that match. A mismatch is
reported and the file is deleted. Downloads run one at a time with a pause
between them and a failed download is retried three times with a growing
delay, because the sources rate-limit clients that hammer them or that send
no User-Agent.

## License

- `manifest.csv` and the scripts are dedicated to the public domain under
  **CC0 1.0**.
- **Each photo keeps its own license**, recorded in its manifest row. Photos
  are not covered by CC0 and are not part of this repository.
