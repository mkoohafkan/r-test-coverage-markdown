# R Package Coverage Reports in Markdown

Generate a Markdown test-coverage report for an R package in GitHub Actions
without without sending data to an external coverage service.

The action runs the package’s tests with coverage enabled, creates a
Markdown report and related coverage files, and adds a summary to the
GitHub Actions run. The Markdown file is written into the checked-out
repository’s workspace, along with a coverage badge. Your workflow
decides whether and where to publish or store it; the action does
not commit files or publish them to a branch.

## Prerequisites

Before calling this action, your workflow must:

- Check out the R package repository.
- Set up R (e.g., via `r-lib/actions/setup-r`).
- Install `covr` and `xml2` (e.g., via `r-lib/actions/setup-r-dependencies`
  and specifying them as extra packages).
- Provide any environment variables required by your package’s tests.

The action uses a `coverage_functions.r` file in its own repository that defines `report_markdown(cov, filename)`.

## Usage

```yaml
name: test-coverage

on:
  push:
    branches: [main, master]
  pull_request:

permissions:
  contents: read

jobs:
  test-coverage:
    runs-on: ubuntu-latest

    # Add any environment variables your package's tests need.
    env:
      SOME_TOKEN: ${{ secrets.SOME_VARIABLE }}

    steps:
      - uses: actions/checkout@v6

      - uses: r-lib/actions/setup-r@v2

      - uses: r-lib/actions/setup-r-dependencies@v2
        with:
          extra-packages: any::covr, any::xml2
          needs: coverage

      - uses: mkoohafkan/r-test-coverage-markdown@v1
```

## Generated files

The action writes these files to the root of the checked-out repository:

- `coverage.md` — Markdown coverage report
- `coverage.svg` — coverage badge
- `cobertura.xml` — Cobertura-format coverage report

It also adds the Markdown report and a line-coverage summary to the GitHub Actions job summary.

## Store or publish the report

The action generates the files but does not commit or publish them. Your workflow controls how they’re stored. For example, you can deploy them to a dedicated branch on pushes to `main` or `master`:

```yaml
      - name: Prepare coverage files
        if: >-
          github.event_name == 'push' &&
          (github.ref == 'refs/heads/main' || github.ref == 'refs/heads/master')
        run: |
          mkdir -p coverage-publish
          cp coverage.svg cobertura.xml coverage.md coverage-publish/

      - name: Publish coverage files
        if: >-
          github.event_name == 'push' &&
          (github.ref == 'refs/heads/main' || github.ref == 'refs/heads/master')
        uses: JamesIves/github-pages-deploy-action@v4
        with:
          branch: gh-test-coverage
          folder: coverage-publish
          clean: true
```

Publishing requires write permission to the repository’s contents. Grant that permission only to workflows that need it.

```yaml
jobs:
  test-coverage:
    permissions:
      contents: write
```

## Examples

Check out a complete workflow [here](https://raw.githubusercontent.com/mkoohafkan/cimir/refs/heads/master/.github/workflows/test-coverage.yaml).
