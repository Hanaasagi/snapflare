/// What became of the file that the user chose last as the picture of the background (F-005,
/// M10.3, third round): the panel shows a line under the swatches when it could not be read, and
/// the swatch takes no press while it is being read.
enum CustomImageStatus: Sendable, Equatable {
    /// Nothing is going on: no file was chosen, or the last one was read, or the user went on.
    case idle
    /// The file is being read, off the main thread.
    case loading
    /// The file is not a picture that could be read: a document, a format with no decoder, a
    /// damaged file, a file that was gone. The picture that there was before stays, and so does
    /// the background.
    case failed
}
