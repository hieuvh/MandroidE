# Transaction Recovery and Resumable Downloads

## File transactions

`FileTransaction` writes `.transactions/<UUID>/journal.json` before moving files. Entries record source, destination, and whether the destination existed. Originals are kept in `originals/<index>`. Receipts or the device list are replaced last. Runtime installation, Magisk ramdisk storage, and device deletion use this mechanism.

After every change succeeds, an atomic file write creates a commit marker. Recovery before that marker restores old data; recovery after it retains the new result. Rollback infers completed steps from file locations and originals so interrupted recovery can resume. Handled transactions move atomically to `.transaction-trash` before recursive removal, avoiding partially deleted journals.

The app holds a per-data-root `flock` for its lifetime using `O_CLOEXEC`. Another instance using that root is rejected before recovery. Recovery finishes before profiles or runtime state are read. Recovery errors block writes and preserve originals. Invalid journals and symlink paths cannot trigger automatic deletion/recovery.

Old staging directories without journals are preserved. Transaction recovery does not adopt surviving emulator processes and does not replace disk backups.

## Resumable downloads

`RuntimeDownload` writes chunks directly to `.downloads/<hash>.part`. The cache key includes URL, size, and checksum. A sidecar stores archive metadata and a strong ETag or Last-Modified value. It avoids opaque URLSession resume data, so written bytes survive process termination.

- Resume requests use Range and If-Range when a validator exists.
- HTTP 206 must have a matching Content-Range offset, total size, and response length.
- HTTP 200 replaces partial data from byte zero instead of appending a full archive.
- A changed validator or HTTP 416 discards the partial file and restarts.
- Network errors and HTTP 408/429/5xx receive up to three retries with 1/2/4-second delays. Cancellation is not retried.
- Exhausted retries and cancellation retain written bytes. Start the same setup flow again to resume.
- Every complete archive, including cached files, passes size/checksum checks before extraction. Invalid caches are removed. Valid caches survive extraction/install failures and are cleared after a successful commit.
- Plan progress is weighted by package size. Data callbacks are limited to roughly ten per second.

URLSession callbacks, continuations, file handles, and cancellation share a lock. The lock is not held across `await`, and completion takes the continuation only once.

## Verification

`RecoveryTests` interrupts each file-move boundary and creates a new recovery instance from disk state. It covers receipts, old/new runtimes, deletion before/after commit, interrupted rollback, retried I/O errors, invalid journals, symlinks, and session locking.

`RuntimeDownloadTests` covers Range/If-Range, cancellation, a new downloader instance, HTTP 200/206/416, transient errors, checksums, corrupt caches, and symlinks. A localhost Python server closes TCP after 64 KiB despite a longer Content-Length; the next request must start at byte 65536 and the completed archive must match its checksum.

Run `bash scripts/test.sh --no-parallel` with localhost sockets allowed. Tests use temporary data and do not boot user devices.

References: [HTTP Range/Content-Range semantics](https://www.rfc-editor.org/rfc/rfc9110.html#name-range-requests), [URLSessionDataDelegate](https://developer.apple.com/documentation/foundation/urlsessiondatadelegate).
