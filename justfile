# The commands for this repository.

# To use a different Typst compiler, set the TYPST environment variable.
typst := env("TYPST", "typst")
version := `sed -n 's/^version = "\(.*\)"/\1/p' typst.toml`
refs := "atom rss sitemap"
local := data_directory() / "typst/packages/local/syndicate" / version

# List the recipes
default:
    @just --list

# Run every check that CI runs. The recipe does not change files.
check: (fmt "--check") spell test
    #!/usr/bin/env bash
    set -euo pipefail
    out=$(mktemp -d)
    trap 'rm -rf "$out"' EXIT
    {{ typst }} eval --root . --in tests/atom.typ 'query(<out>).first().value' | jq -j . | cmp - tests/ref/atom.xml
    {{ typst }} compile --root . docs/manual.typ "$out/manual.pdf"

# Run the tests and compile the README examples. `--update` writes tests/ref again first.
test *flags:
    #!/usr/bin/env bash
    set -euo pipefail
    update={{ if flags == "--update" { "1" } else if flags == "" { "" } else { error("test: unknown flag `" + flags + "` (known: --update)") } }}
    out=$(mktemp -d)
    trap 'rm -rf "$out" _readme-example.typ' EXIT
    failed=0
    pass() { echo "ok    $1"; }
    fail() { echo "FAIL  $1"; [ -s "$out/err" ] && sed 's/^/      /' "$out/err"; failed=1; }
    compiles() { {{ typst }} compile --root . "$@" 2>"$out/err"; }

    # Reference documents. Bundle export writes them to disk. This step is
    # first, because the tests that follow compare their output with tests/ref.
    if compiles --features bundle --format bundle --input update=1 tests/bundle/site.typ "$out/site"; then
        for name in {{ refs }}; do
            ref=tests/ref/$name.xml
            if [ -n "$update" ]; then
                cp "$out/site/$name.xml" "$ref" && echo "wrote $ref"
            elif diff -u "$ref" "$out/site/$name.xml" >"$out/err"; then
                pass "$ref"
            else
                fail "$ref is out of date; run \`just test --update\` and examine the diff"
            fi
        done
    else
        fail tests/bundle/site.typ
    fi

    # These tests must compile. They use `assert` to examine their output.
    for f in tests/*.typ; do
        if compiles "$f" "$out/out.pdf"; then pass "$f"; else fail "$f"; fi
    done

    # These tests must fail with the message in their `// error:` line.
    for f in tests/fail/*.typ; do
        expected=$(sed -n 's|^// error: ||p' "$f" | head -n 1)
        if [ -z "$expected" ]; then
            : >"$out/err"; fail "$f (missing \`// error:\` line)"
        elif compiles "$f" "$out/out.pdf"; then
            fail "$f (compiled, but expected an error)"
        elif grep -qF -- "$expected" "$out/err"; then
            pass "$f"
        else
            fail "$f (expected an error containing: $expected)"
        fi
    done

    # README examples. Each ```typ block that imports the package must compile.
    awk -v out="$out" '
        /^```typ$/ { n++; file = sprintf("%s/example-%02d.typ", out, n); buf = ""; inside = 1; next }
        /^```$/ && inside { if (buf ~ /@preview\/syndicate:/) printf "%s", buf > file; inside = 0; next }
        inside { buf = buf $0 "\n" }
    ' README.md
    for f in "$out"/example-*.typ; do
        name="README.md $(basename "$f" .typ)"
        sed 's|@preview/syndicate:{{ version }}|/lib.typ|' "$f" >_readme-example.typ
        if grep -q '@preview/syndicate' _readme-example.typ; then
            : >"$out/err"; fail "$name (imports a version other than {{ version }})"
        elif compiles _readme-example.typ "$out/out.pdf"; then
            pass "$name"
        else
            fail "$name"
        fi
    done

    exit $failed

# Format every file (treefmt.toml). `just fmt --check` only reports (CI uses it).
fmt *flags:
    treefmt {{ if flags == "--check" { "--ci" } else { flags } }}

# Find spelling errors with typos
spell:
    typos

# Compile the manual to docs/manual.pdf
manual:
    {{ typst }} compile --root . docs/manual.typ docs/manual.pdf

# Put the package files into dist/syndicate/<version>
package:
    rm -rf dist
    mkdir -p dist/syndicate/{{ version }}
    cp -r README.md CHANGELOG.md LICENSE typst.toml lib.typ src dist/syndicate/{{ version }}/

# Install the package on this computer as @local/syndicate:<version>
install:
    rm -rf "{{ local }}"
    mkdir -p "{{ local }}"
    cp -r README.md CHANGELOG.md LICENSE typst.toml lib.typ src "{{ local }}/"

# Remove the package from this computer
uninstall:
    rm -rf "{{ local }}"

# Remove the files that the recipes make
clean:
    rm -rf dist _readme-example.typ

# Release version X.Y.Z on master. `--check` only validates. CI publishes the release.
release version *flags:
    #!/usr/bin/env bash
    set -euo pipefail
    new={{ version }}
    old=$(sed -n 's/^version = "\(.*\)"/\1/p' typst.toml)
    error() { echo "release: $*" >&2; exit 1; }
    case "{{ flags }}" in
        "") check=false ;;
        --check) check=true ;;
        *) error "unknown flag '{{ flags }}' (known: --check)" ;;
    esac

    # Make sure that the release can start.
    [[ "$new" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || error "use the format MAJOR.MINOR.PATCH for the version, for example 1.2.3"
    [ "$(git branch --show-current)" = master ] || error "release from the master branch"
    [ -z "$(git status --porcelain)" ] || error "commit or stash your changes first"
    git fetch --quiet --tags origin
    [ "$(git rev-parse HEAD)" = "$(git rev-parse '@{u}')" ] || error "HEAD differs from upstream; push or pull first"
    ! git rev-parse --quiet --verify "refs/tags/v$new" >/dev/null || error "the tag v$new exists"
    if [ "$new" != "$old" ]; then
        [ "$(printf '%s\n%s\n' "$old" "$new" | sort -V | tail -n 1)" = "$new" ] || error "use a version that is greater than $old"
    fi
    notes=$(awk '/^## / { if (found) exit } /^## Unreleased$/ { found = 1; next } found' CHANGELOG.md)
    [ -n "$(tr -d '[:space:]' <<<"$notes")" ] || error "write the release notes below '## Unreleased' in CHANGELOG.md"
    if [ "$check" = true ]; then
        just check
        echo "v$new is ready"
        exit 0
    fi

    # Write the new version into the files.
    trap 'echo "release: stopped. To discard the changes, run: git checkout ." >&2' ERR
    sed -i.bak "s/^version = \"$old\"/version = \"$new\"/" typst.toml
    sed -i.bak "s|@preview/syndicate:$old|@preview/syndicate:$new|g" README.md docs/manual.typ
    sed -i.bak "s|releases/download/v$old/manual.pdf|releases/download/v$new/manual.pdf|g" README.md CHANGELOG.md
    sed -i.bak "s/^## Unreleased$/## $new ($(date +%Y-%m-%d))/" CHANGELOG.md
    rm -f typst.toml.bak README.md.bak docs/manual.typ.bak CHANGELOG.md.bak

    # Do the checks and compile the manual again.
    just check
    just manual

    git commit --quiet --all --message "Release $new"
    git tag --annotate "v$new" --message "syndicate $new"
    git push --atomic origin HEAD "v$new"
    echo "release: pushed v$new. CI publishes the GitHub release and pushes the Universe branch. Open the pull request by hand (see the job summary)."
