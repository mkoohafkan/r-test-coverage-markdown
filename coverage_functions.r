#' Save covr results as a Markdown report
#'
#' Creates a Markdown report with a linked per-file summary table and
#' annotated source.
#'
#' @param x A coverage object. Defaults to running
#'   [covr::package_coverage()].
#' @param file The report filename.
#'
#' @return The absolute path of the report file, invisibly.
#'
#' @examples
#' \dontrun{
#' cov <- covr::package_coverage()
#' report_markdown(cov, file = "coverage-report.md")
#' }
#'
#' @export
report_markdown <- function(
  x = covr::package_coverage(),
  file = file.path(tempdir(), "coverage-report.md")
) {
  line_data <- covr::tally_coverage(x, by = "line")

  annotated <- capture.output(
    covr::annotate_coverage(x, context = Inf, max_lines = Inf)
  )
  annotated_text <- paste(annotated, collapse = "\n")

  filenames <- annotated_filenames(annotated_text)
  file_ids <- markdown_header_ids(filenames)

  package_info <- attr(x, "package")
  package_name <- if (!is.null(package_info)) {
    package_info$package
  } else {
    NULL
  }

  percentage <- sprintf("%.2f%%", covr::percent_coverage(x))
  title <- if (is.null(package_name) || !nzchar(package_name)) {
    paste0("Coverage - ", percentage)
  } else {
    paste0(package_name, " coverage - ", percentage)
  }

  lines <- c(
    paste0("# ", title),
    "",
    markdown_file_summary(line_data, filenames, file_ids),
    annotated_to_markdown(annotated_text)
  )

  dir.create(dirname(file), recursive = TRUE, showWarnings = FALSE)
  file <- file.path(
    normalizePath(dirname(file), mustWork = TRUE),
    basename(file)
  )
  writeLines(lines, file)

  invisible(file)
}


# Extract filenames from annotate_coverage() output.
annotated_filenames <- function(x) {
  rows <- strsplit(x, "\n", fixed = TRUE)[[1]]

  filenames <- rows[
    nzchar(trimws(rows)) &
      !grepl("^\\s*\\d+\\s+\\|", rows)
  ]

  unique(filenames)
}


# Return per-file line totals and coverage values.
file_line_stats <- function(line_data, filename) {
  rows <- line_data[
    !is.na(line_data$filename) & line_data$filename == filename,
    ,
    drop = FALSE
  ]

  if (!NROW(rows)) {
    return(c(lines = 0, covered = 0))
  }

  # Count each source line once. If it has multiple tally rows, use its
  # least-covered tally value.
  line_numbers <- unique(rows$line)
  values <- vapply(line_numbers, function(line) {
    line_values <- rows$value[rows$line == line]
    min(line_values, na.rm = TRUE)
  }, numeric(1))

  c(
    lines = length(values),
    covered = sum(values > 0, na.rm = TRUE)
  )
}


# Create one summary table with linked file rows and a Total row.
markdown_file_summary <- function(line_data, filenames, file_ids) {
  out <- c(
    "| File | Lines | Covered | Coverage |",
    "| --- | ---: | ---: | ---: |"
  )

  stats <- lapply(filenames, function(filename) {
    file_line_stats(line_data, filename)
  })

  for (i in seq_along(filenames)) {
    lines <- stats[[i]][["lines"]]
    covered <- stats[[i]][["covered"]]
    percentage <- if (lines > 0) {
      sprintf("%.2f%%", 100 * covered / lines)
    } else {
      "NA"
    }

    out <- c(
      out,
      paste0(
        "| [", markdown_escape(filenames[[i]]), "](#", file_ids[[i]], ")",
        " | ", lines,
        " | ", covered,
        " | ", percentage,
        " |"
      )
    )
  }

  total_lines <- sum(vapply(stats, `[[`, numeric(1), "lines"))
  total_covered <- sum(vapply(stats, `[[`, numeric(1), "covered"))
  total_percentage <- if (total_lines > 0) {
    sprintf("%.2f%%", 100 * total_covered / total_lines)
  } else {
    "NA"
  }

  c(
    out,
    paste0(
      "| Total | ", total_lines,
      " | ", total_covered,
      " | ", total_percentage,
      " |"
    )
  )
}


# Convert annotate_coverage() output to Markdown sections and tables.
annotated_to_markdown <- function(x) {
  rows <- strsplit(x, "\n", fixed = TRUE)[[1]]
  out <- character()
  table_open <- FALSE

  for (row in rows) {
    # Require whitespace around annotation separators so source operators
    # such as || are not mistaken for separators.
    parts <- regmatches(
      row,
      regexec(
        "^\\s*(\\d+)\\s+\\|\\s*(.*?)\\s+\\|\\s+(.*)$",
        row,
        perl = TRUE
      )
    )[[1]]

    if (length(parts)) {
      if (!table_open) {
        out <- c(
          out,
          "| Line | Coverage | Source |",
          "| ---: | :--- | :--- |"
        )
        table_open <- TRUE
      }

      line <- parts[[2]]
      annotation_coverage <- trimws(parts[[3]])
      source <- parts[[4]]

      # annotate_coverage() marks zero-hit lines with !!0. Render them as
      # "!" to match the original report's convention.
      is_missed <- identical(annotation_coverage, "!!0") ||
        identical(annotation_coverage, "0")

      coverage <- if (!nzchar(annotation_coverage)) {
        ""
      } else if (is_missed) {
        "!"
      } else {
        paste0(annotation_coverage, "x")
      }

      if (is_missed) {
        line <- paste0("**", line, "**")
        coverage <- paste0("**", markdown_escape(coverage), "**")
      } else {
        coverage <- markdown_escape(coverage)
      }

      source_cell <- markdown_source_cell(source, bold = is_missed)

      out <- c(
        out,
        paste0(
          "| ", line,
          " | ", coverage,
          " | ", source_cell,
          " |"
        )
      )
    } else if (nzchar(trimws(row))) {
      # Use each filename as a plain Markdown heading.
      table_open <- FALSE
      out <- c(out, "", paste0("## ", row), "")
    }
  }

  out
}


# Format source text as a Markdown table cell.
markdown_source_cell <- function(x, bold = FALSE) {
  if (!nzchar(x)) {
    return("")
  }

  is_comment <- grepl("^[[:space:]]*#", x)

  # Escape literal pipes so they do not split the Markdown table cell.
  x <- gsub("|", paste0("\\", "|"), x, fixed = TRUE)
  source <- markdown_code_span(x)

  if (is_comment) {
    paste0("*", source, "*")
  } else if (bold) {
    paste0("**", source, "**")
  } else {
    source
  }
}


# Escape pipe characters in Markdown table text.
markdown_escape <- function(x) {
  gsub("|", paste0("\\", "|"), x, fixed = TRUE)
}


# Wrap text in a Markdown code span using a delimiter absent from the text.
markdown_code_span <- function(x) {
  if (!nzchar(x)) {
    return("")
  }

  matches <- gregexpr("`+", x, perl = TRUE)
  runs <- unlist(regmatches(x, matches), use.names = FALSE)
  fence <- strrep("`", if (length(runs)) max(nchar(runs)) + 1L else 1L)

  paste0(fence, x, fence)
}


# Generate GitHub-style heading IDs, adding suffixes for duplicate headings.
markdown_header_ids <- function(headers) {
  ids <- character(length(headers))

  for (i in seq_along(headers)) {
    id <- tolower(gsub("[^[:alnum:] -]", "", headers[[i]]))
    id <- gsub("[[:space:]]+", "-", id)

    if (!nzchar(id)) {
      id <- "section"
    }

    base <- id
    suffix <- 0L

    while (id %in% ids[seq_len(i - 1L)]) {
      suffix <- suffix + 1L
      id <- paste0(base, "-", suffix)
    }

    ids[[i]] <- id
  }

  ids
}
