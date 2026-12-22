# R/messages.R

#' Make text literal inside a cli message.
#'
#' cli evaluates `{...}` in every message template and list item, so text from
#' a caller or from the corpus must go through this before it is pasted into
#' one. A value cli substitutes itself, as in `"{x}"`, does not need it.
#' @noRd
.cli_literal <- function(x) {
  gsub("}", "}}", gsub("{", "{{", x, fixed = TRUE), fixed = TRUE)
}
