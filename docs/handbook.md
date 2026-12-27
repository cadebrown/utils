# Write a guide that survives the next update

Start with the task. Give one working path, explain the trade-off, and show how the reader can tell it worked. Preserve the reason for a decision while removing private incident details.

## Suggested page shape

1. What a person should be able to do and the prerequisites.
2. A short, reproducible example with safe inputs.
3. The expected result and a way to check it independently.
4. What changes, what is reversible and how to recover.
5. The alternatives, the reason for this choice and a condition for revisiting it.
6. Evidence linked to a version, platform and verification date where relevant.

Distinguish proposed designs, documented upstream behavior and results actually observed in testing. A passing build alone cannot verify a new system configuration.

## Keep the public build independent

Markdown is the source. The current preview uses [mdBook](https://rust-lang.github.io/mdBook/). From the repository root, run `mdbook build` and open `book/index.html`. Check search, navigation, narrow displays and links. Inspect generated output as well as source.

A separate private handbook can use the same format. Its content, attachments, search index and build logs should never enter the public build environment. Removing a link from navigation does not remove the underlying file. Use a public example instead of filtering a real machine dump.

The public site can describe tested versions, supported platforms and documented examples. Each consumer decides which real observations belong in its own private records.
