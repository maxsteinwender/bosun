# Contributing

Bosun is a side project by one person. Bug reports and ideas are welcome as [issues](https://github.com/maxsteinwender/bosun/issues). Please open an issue before you write a larger change, so that we can agree on it first.

For a pull request:

- Run the tests with ⌘U in Xcode. New behavior needs a test.
- Text in the code is English. German goes into `Localizable.xcstrings`. A test fails if a translation is missing.
- Every view has previews: a normal case, an empty one and an edge case.
- Bosun only writes frontmatter lines and never uses force, reset or stash. Please keep it that way.

Found a security problem? Please report it privately under Security › Report a vulnerability, not as an issue.
