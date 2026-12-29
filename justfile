# The commands for this repository.

name := `sed -n 's/^name = "\(.*\)"/\1/p' typst.toml`
version := `sed -n 's/^version = "\(.*\)"/\1/p' typst.toml`

# The files of the package. `just package` copies them, Typst Universe gets them.
files := "README.md CHANGELOG.md LICENSE typst.toml lib.typ src"

# List the recipes
default:
    @just --list

# Format every file (treefmt.toml). `just fmt --check` only reports.
fmt *flags:
    treefmt {{ if flags == "--check" { "--ci" } else { flags } }}

# Find spelling errors (typos)
lint:
    typos

# Compile the tests, the examples and the README examples. Writes no files in the repository.
test *flags:
    #!/usr/bin/env bash
    set -euo pipefail
    # `just test --update` writes tests/ref again first. Examine the diff after it.
    update={{ if flags == "--update" { "1" } else if flags == "" { "" } else { error("test: unknown flag `" + flags + "` (known: --update)") } }}
    tmp="$(mktemp -d)"
    trap 'rm -rf "${tmp}"' EXIT
    out="${tmp}/out"
    mkdir "${out}"
    just package "${tmp}" >/dev/null
    failed=0
    pass() { echo "ok    $1"; }
    fail() { echo "FAIL  $1"; [ -s "${out}/err" ] && sed 's/^/      /' "${out}/err"; failed=1; }
    compiles() { typst compile "$@" 2>"${out}/err"; }

    # Reference documents. Bundle export writes them to disk. This step is
    # first, because the tests that follow compare their output with tests/ref.
    if compiles --root . --features bundle --format bundle --input update=1 tests/bundle/site.typ "${out}/site"; then
        for name in atom rss sitemap; do
            ref="tests/ref/${name}.xml"
            if [ -n "${update}" ]; then
                cp "${out}/site/${name}.xml" "${ref}" && echo "wrote ${ref}"
            elif diff -u "${ref}" "${out}/site/${name}.xml" >"${out}/err"; then
                pass "${ref}"
            else
                fail "${ref} is out of date; run \`just test --update\` and examine the diff"
            fi
        done
    else
        fail tests/bundle/site.typ
    fi

    # The typst eval procedure of the manual and the README.
    if typst eval --root . --in tests/atom.typ 'query(<out>).first().value' 2>"${out}/err" | jq -j . | cmp - tests/ref/atom.xml >>"${out}/err" 2>&1; then
        pass "typst eval tests/atom.typ"
    else
        fail "typst eval tests/atom.typ (output differs from tests/ref/atom.xml)"
    fi

    # These tests must compile. They use `assert` to examine their output.
    for f in tests/*.typ; do
        if compiles --root . "${f}" "${out}/out.pdf"; then pass "${f}"; else fail "${f}"; fi
    done

    # These tests must fail with the message in their `// error:` line.
    for f in tests/fail/*.typ; do
        expected="$(sed -n 's|^// error: ||p' "${f}" | head -n 1)"
        if [ -z "${expected}" ]; then
            : >"${out}/err"; fail "${f} (missing \`// error:\` line)"
        elif compiles --root . "${f}" "${out}/out.pdf"; then
            fail "${f} (compiled, but expected an error)"
        elif grep -qF -- "${expected}" "${out}/err"; then
            pass "${f}"
        else
            fail "${f} (expected an error containing: ${expected})"
        fi
    done

    # README examples. Each ```typ or ```typst block that imports the package must compile.
    # Blocks with a tag (for example `no-run`) do not match and are not compiled.
    mkdir "${out}/readme"
    awk -v dir="${out}/readme" '
        /^```(typ|typst)$/ { n++; file = sprintf("%s/example-%02d.typ", dir, n); buf = ""; inside = 1; next }
        /^```$/ && inside { if (buf ~ /@preview\/{{ name }}:/) printf "%s", buf > file; inside = 0; next }
        inside { buf = buf $0 "\n" }
    ' README.md
    for f in "${out}"/readme/example-*.typ; do
        [ -e "${f}" ] || continue
        label="README.md $(basename "${f}" .typ)"
        if awk -v want="@preview/{{ name }}:{{ version }}" 'match($0, /@preview\/{{ name }}:[0-9.]+/) && substr($0, RSTART, RLENGTH) != want { bad = 1 } END { exit !bad }' "${f}"; then
            : >"${out}/err"; fail "${label} (imports a version other than {{ version }})"
        elif compiles --package-path "${tmp}" "${f}" "${out}/out.pdf"; then
            pass "${label}"
        else
            fail "${label}"
        fi
    done

    exit "${failed}"

# Everything CI runs: format check, lint, tests, manual. Writes no files in the repository.
check: (fmt "--check") lint test
    #!/usr/bin/env bash
    set -euo pipefail
    tmp="$(mktemp -d)"
    trap 'rm -rf "${tmp}"' EXIT
    typst compile --root . docs/manual.typ "${tmp}/manual.pdf"

# Build the files that the repository keeps: docs/manual.pdf
doc:
    SOURCE_DATE_EPOCH=0 typst compile --root . docs/manual.typ docs/manual.pdf

# Copy the package files into <out>/<namespace>/<name>/<version>
package out="dist" namespace="preview":
    #!/usr/bin/env sh
    set -eu
    dest="{{ out }}/{{ namespace }}/{{ name }}/{{ version }}"
    rm -rf "${dest}"
    mkdir -p "${dest}"
    tar -cf - {{ files }} | tar -xf - -C "${dest}"
    echo "package: ${dest}"

# Install the package as @local/<name>:<version>
install: (package data_directory() / "typst" / "packages" "local")

# Remove the package from @local
uninstall:
    rm -rf "{{ data_directory() / "typst" / "packages" / "local" / name / version }}"

# Remove the files that the recipes make
clean:
    rm -rf dist

# Write a new version into typst.toml, the imports, the links and CHANGELOG.md
bump new:
    #!/usr/bin/env sh
    set -eu
    old="{{ version }}"
    new="{{ new }}"
    printf '%s' "${new}" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' \
        || { echo "bump: version '${new}' is not X.Y.Z" >&2; exit 1; }
    [ -z "$(git status --porcelain)" ] || { echo "bump: working tree is not clean; commit first" >&2; exit 1; }
    # Imports (@preview/<name>:<version>) and links to a tag (/v<version>/).
    git grep -lF -e "@preview/{{ name }}:${old}" -e "/v${old}/" -- ':!CHANGELOG.md' | while read -r f; do
        sed -i.bak -e "s|@preview/{{ name }}:${old}|@preview/{{ name }}:${new}|g" -e "s|/v${old}/|/v${new}/|g" "${f}"
        rm "${f}.bak"
    done
    sed -i.bak "s/^version = \"${old}\"/version = \"${new}\"/" typst.toml
    rm typst.toml.bak
    awk -v new="${new}" -v date="$(date +%Y-%m-%d)" \
        '{ print } /^## \[Unreleased\]$/ { print ""; print "## [" new "] - " date }' CHANGELOG.md > CHANGELOG.md.new
    mv CHANGELOG.md.new CHANGELOG.md
    echo "bump: ${old} -> ${new}. Move the notes below '## [${new}]' in CHANGELOG.md, run just doc, then commit."

# Print the notes of a version from CHANGELOG.md
notes version=version:
    @awk -v v="{{ version }}" '/^## \[/ { if (found) exit; found = (index($0, "## [" v "]") == 1); next } found' CHANGELOG.md

# Tag v<version> and push the tag. `--check` validates only. CI then checks the package and publishes the GitHub Release.
release *flags:
    #!/usr/bin/env sh
    set -eu
    version="{{ version }}"
    tag="v${version}"
    case "{{ flags }}" in
        "" | --check) ;;
        *) echo "release: unknown flag '{{ flags }}' (known: --check)" >&2; exit 1 ;;
    esac
    ! git rev-parse -q --verify "refs/tags/${tag}" >/dev/null \
        || { echo "release: tag ${tag} exists; run just bump" >&2; exit 1; }
    grep -Eq "^## \[${version}\] - [0-9]{4}-[0-9]{2}-[0-9]{2}$" CHANGELOG.md \
        || { echo "release: CHANGELOG.md has no '## [${version}] - YYYY-MM-DD' section; run just bump" >&2; exit 1; }
    [ -n "$(just notes | tr -d '[:space:]')" ] \
        || { echo "release: the CHANGELOG.md section of ${version} is empty" >&2; exit 1; }
    [ -z "$(git status --porcelain)" ] || { echo "release: working tree is not clean; commit first" >&2; exit 1; }
    git fetch -q origin
    [ "$(git rev-parse HEAD)" = "$(git rev-parse '@{u}')" ] \
        || { echo "release: HEAD differs from upstream; push or pull first" >&2; exit 1; }
    just check
    if [ "{{ flags }}" = --check ]; then
        echo "release: ${tag} is ready"
        exit 0
    fi
    git tag -a "${tag}" -m "{{ name }} ${version}"
    git push origin "${tag}"
    echo "release: pushed ${tag}. CI checks the package and publishes the GitHub Release. Then run just submit."

# Push the package of the GitHub Release v<version> to a fork of typst/packages. Open the pull request by hand.
submit fork="bfeitknecht/packages":
    #!/usr/bin/env bash
    set -euo pipefail
    name="{{ name }}"
    version="{{ version }}"
    fork="{{ fork }}"
    branch="${name}-${version}"
    tmp="$(mktemp -d)"
    trap 'rm -rf "${tmp}"' EXIT
    # The archive that CI checked with the package check of typst/packages.
    gh release download "v${version}" --pattern "${name}-${version}.tar.gz" --dir "${tmp}"
    # Start at the last typst/packages commit that the fork has: the pull request then
    # holds only this package, and the fork needs no sync.
    base="$(gh api "repos/typst/packages/compare/main...${fork%%/*}:${fork#*/}:main" --jq .merge_base_commit.sha)"
    git init -q "${tmp}/packages"
    cd "${tmp}/packages"
    git remote add fork "git@github.com:${fork}.git"
    git sparse-checkout set "packages/preview/${name}"
    git fetch -q --depth 1 --filter=blob:none fork "${base}"
    git switch -q -c "${branch}" FETCH_HEAD
    dest="packages/preview/${name}/${version}"
    rm -rf "${dest}"
    mkdir -p "${dest}"
    tar -xzf "${tmp}/${name}-${version}.tar.gz" -C "${dest}"
    git add "${dest}"
    git commit -q -m "${name}:${version}"
    git push -q --force fork "HEAD:refs/heads/${branch}"
    echo "submit: pushed ${branch} to ${fork}. Write the pull request text into a file, then run:"
    echo "  gh pr create --repo typst/packages --base main --head ${fork%%/*}:${branch} --title '${name}:${version}' --body-file <file>"
