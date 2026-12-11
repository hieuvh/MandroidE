#pragma once
#include <stddef.h>
#include <sys/types.h>
// Stable libarchive read API supplied by macOS. No extraction to the filesystem.
struct archive;
struct archive_entry;
struct archive *archive_read_new(void);
int archive_read_support_filter_xz(struct archive *);
int archive_read_support_filter_gzip(struct archive *);
int archive_read_support_format_raw(struct archive *);
int archive_read_open_memory(struct archive *, const void *, size_t);
int archive_read_next_header(struct archive *, struct archive_entry **);
ssize_t archive_read_data(struct archive *, void *, size_t);
int archive_filter_code(struct archive *, int);
int archive_read_free(struct archive *);
