# Contributing

The flake (`flake.nix`) gives the tools. Run `nix develop`, or let direnv load `.envrc`. The
tools are:

- [Typst](https://typst.app) 0.15
- [just](https://just.systems)
- [treefmt](https://github.com/numtide/treefmt) with typstyle, nixfmt, prettier and taplo
- [typos](https://github.com/crate-ci/typos)
- [jq](https://github.com/jqlang/jq)

## Recipes

The recipes are in `justfile`.

| Recipe                       | Description                                                                          |
| ---------------------------- | ------------------------------------------------------------------------------------ |
| `just`                       | Show the list of recipes.                                                            |
| `just check`                 | Run every check that CI runs. The recipe does not change files.                      |
| `just test`                  | Run the tests and compile the README examples.                                       |
| `just test --update`         | Write `tests/ref/*.xml` again, then run the tests. Examine the diff after this step. |
| `just fmt`                   | Format every file (`treefmt.toml`).                                                  |
| `just fmt --check`           | Show the files with a bad format, and fail if there are such files.                  |
| `just spell`                 | Find spelling errors.                                                                |
| `just manual`                | Compile `docs/manual.pdf`.                                                           |
| `just package`               | Put the package files into `dist/syndicate/<version>`.                               |
| `just install`               | Install the package on this computer as `@local/syndicate:<version>`.                |
| `just uninstall`             | Remove the package from this computer.                                               |
| `just clean`                 | Remove the files that the recipes make.                                              |
| `just release X.Y.Z`         | Release version X.Y.Z. Refer to [Releases](#releases).                               |
| `just release X.Y.Z --check` | Do only the checks of the release. The recipe does not change files.                 |

To use a different Typst compiler, set `TYPST`, for example `TYPST=~/typst-0.15.0 just test`.

## Tests

- The files `tests/*.typ` must compile. They use `assert` to examine their output. They also
  compare the feeds and sitemaps with the reference files in `tests/ref`.
- The files `tests/fail/*.typ` must fail with the message in their first `// error:` line.
- The files `tests/ref/*.xml` must be equal to the documents that `tests/bundle/site.typ` writes
  with bundle export. If you change the output intentionally, run `just test --update`. Then
  examine the diff.
- Each `typ` code block in the README that imports `@preview/syndicate` must compile. Thus, each
  of these blocks must be a complete example.

## Documentation

The doc comments (`///`) of the public functions use the format of
[tidy](https://typst.app/universe/package/tidy). `docs/manual.typ` makes the reference from these
comments. The manual shows the result of the code in each `examplec` block. When you change the
documentation, run `just manual` to compile the PDF again.

Write all comments and documentation in
[ASD-STE100 Simplified Technical English](https://www.asd-ste100.org):

- Write a maximum of 20 words in an instruction and 25 words in a description.
- Write one instruction in each sentence.
- Use the active voice and simple tenses.
- Use one word for one meaning. Do not use synonyms.

## Releases

### Configuration

Do these steps one time in the settings of the GitHub repository:

1. Make a personal access token. You can use one of these two token types:
   - **Classic token** (scope `public_repo`): This token pushes the branch and opens the pull request automatically.
   - **Fine-grained token** (access to your fork of `packages` with `Contents: Read and write`): This token pushes the branch. It cannot open the pull request, because GitHub does not permit access to other repositories. The workflow gives a link to open the pull request manually.
2. Add the token as the repository secret `UNIVERSE_TOKEN`.
3. Add the repository variable `UNIVERSE_SUBMIT` with the value `true` to submit releases to Typst
   Universe. If this variable is not `true`, the workflow publishes the GitHub release and skips
   the pull request to Typst Universe.
4. Optional: add the repository variable `UNIVERSE_REPO` if your fork of `typst/packages` has a
   different name. The default is `github.com/<repository owner>/packages`. If the fork does not
   exist, the release workflow makes it.

### Procedure

1. Write the release notes below the heading `## Unreleased` in `CHANGELOG.md`.
2. Merge all changes into `master`.
3. On `master`, run `just release X.Y.Z --check`. This step does only the checks.
4. On `master`, run `just release X.Y.Z`.

The recipe does these steps:

1. It makes sure that the version is correct, the working tree is clean and `master` is equal to
   its upstream branch.
2. It writes the new version into `typst.toml`, the README, `docs/manual.typ` and
   `CHANGELOG.md`.
3. It runs `just check` and compiles the manual again (`just manual`).
4. It commits the changes, adds the tag `vX.Y.Z` and pushes the commit and the tag.

The tag starts the release workflow (`.github/workflows/release.yaml`). The workflow does these
steps:

1. It runs the tests and puts the package files into `dist`.
2. It makes a GitHub release with the release notes and the manual.
3. If `UNIVERSE_SUBMIT` is `true`, it pushes the package to your fork of `typst/packages`.
4. It opens the pull request `syndicate:X.Y.Z` to `typst/packages`. If the token cannot open the pull request, the workflow gives a link to open it manually.

The typst/packages maintainers then examine the pull request. If they ask for changes, make a
new patch release.
