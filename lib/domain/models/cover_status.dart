/// Whether a book's cover image has been extracted to the local cache.
///
/// Stored as an integer index in SQLite (`Books.coverStatus`); do not reorder.
enum CoverStatus {
  /// Not yet checked (existing books migrated from schema v2).
  unknown,

  /// Cover image is saved in the local covers cache.
  present,

  /// Book has no usable cover image.
  absent,
}
