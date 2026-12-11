# Contributing to syndicate

## Tools

The tools come from `flake.nix`. Use `nix develop`, or direnv with the `.envrc` file. The
formatters are in `treefmt.toml`. `just fmt`, `nix fmt`, CI and Zed (`.zed/settings.json`) all
use them.

## Recipes

Run `just` to see the list of recipes.

| Recipe                   | Description                                                                          |
| ------------------------ | ------------------------------------------------------------------------------------ |
| `just fmt`               | Format all files. `just fmt --check` only shows the bad files.                       |
| `just lint`              | Find spelling errors.                                                                |
| `just test`              | Compile the tests, the examples and the README examples.                             |
| `just check`             | Do all the checks that CI does.                                                      |
| `just doc`               | Build the files that the repository keeps: `docs/manual.pdf`.                        |
| `just package [out]`     | Copy the package files into `<out>/preview/syndicate/<version>`.                     |
| `just install`           | Install the package as `@local/syndicate`.                                           |
| `just uninstall`         | Remove the package from `@local`.                                                    |
| `just clean`             | Remove the files that the recipes make.                                              |
| `just bump X.Y.Z`        | Write a new version into all files.                                                  |
| `just notes [X.Y.Z]`     | Show the release notes of a version from `CHANGELOG.md`.                             |
| `just release [--check]` | Tag `v<version>` and push the tag. `--check` validates only.                         |
| `just submit`            | Push the released package to the fork of `typst/packages`.                           |
| `just test --update`     | Write `tests/ref/*.xml` again, then run the tests. Examine the diff after this step. |

## CI

- `format.yaml` runs `nix fmt -- --ci`.
- `ci.yaml` runs `just check` with the tools of `flake.lock`. It also runs `just test` with the
  minimum Typst version, the `compiler` field in `typst.toml`.
- `release.yaml` runs on a tag `v<version>`. It runs `just check` and makes the package. It
  checks the package with the image of the `typst/packages` bot
  (`ghcr.io/typst/package-check`). Then it publishes the GitHub Release with the notes from
  `CHANGELOG.md`, the manual and the package archive.

## Release

1. Write the changes below `## [Unreleased]` in `CHANGELOG.md`.
2. Run `just bump X.Y.Z`. Move the notes below the new `## [X.Y.Z] - YYYY-MM-DD` heading.
3. Run `just doc`. Commit and push to `master`.
4. Run `just release --check`, then `just release`.
5. Wait for the `Release` workflow. If it fails, fix the problem and release a new patch
   version. Do not move a tag.

## Typst Universe

CI does not submit the package. After the GitHub Release:

1. Run `just submit`. It pushes the package archive of the GitHub Release to the branch
   `syndicate-X.Y.Z` of the fork `bfeitknecht/packages`.
2. Write the pull request text. Use the template of `typst/packages`: new package or update,
   a description, and the reasons for any allowed lint.
3. Run the `gh pr create` command that `just submit` shows.

## Notes

### Tests

- The files `tests/*.typ` must compile. They use `assert` to examine their output. They also
  compare the feeds and sitemaps with the reference files in `tests/ref`.
- The files `tests/fail/*.typ` must fail with the message in their first `// error:` line.
- The files `tests/ref/*.xml` must be equal to the documents that `tests/bundle/site.typ` writes
  with bundle export. If you change the output intentionally, run `just test --update`. Then
  examine the diff.
- The output of `typst eval` on `tests/atom.typ`, through `jq -j .`, must be equal to
  `tests/ref/atom.xml`. The manual and the README show this procedure.
- Each `typ` code block in the README that imports `@preview/syndicate` must compile. Thus, each
  of these blocks must be a complete example. Tag a fragment as `typ no-run`.
- `.typos.toml` excludes `tests/fail/xml-unknown-key.typ`, because it spells `namespace`
  incorrectly on purpose.

### Documentation

The doc comments (`///`) of the public functions use the format of
[tidy](https://typst.app/universe/package/tidy). `docs/manual.typ` makes the reference from these
comments. The manual shows the result of the code in each `examplec` block. When you change the
documentation, run `just doc` to compile the PDF again.

Write all comments and documentation in
[ASD-STE100 Simplified Technical English](https://www.asd-ste100.org):

- Write a maximum of 20 words in an instruction and 25 words in a description.
- Write one instruction in each sentence.
- Use the active voice and simple tenses.
- Use one word for one meaning. Do not use synonyms.
