# mapped

A file's `u64` words, read where the host keeps them: `MappedFile::open(&file)?.words()` is a `&[u64]`, and nothing is
copied.

- **The length has to be a multiple of 8.** `open` refuses any other by name, and maps nothing for an empty file.
- **No contract of `open` gives the number of words,** since the file's length is read inside. `words().len()` has it, so
  a caller checks that before it indexes.
- **An error of `open` tells the file's length, but not its path,** since it takes a `File`. The caller adds the path.
- **No contract covers a file that changes while it is mapped.** Linux shows a write to it in the words, and raises
  SIGBUS for a word past the end of a file that got shorter. So replace a file by renaming a new one over it: the mapping
  keeps the old one's words.
- **What the file holds is known only through `main`'s `requires trust`.** `mapping().words()` then shows a caller with the
  same clause that the trust holds of the words' bytes.
- **Dropping it unmaps the pages in runs below 256 KiB,** the most that the memory model lets a program unmap at once
  from a file.
