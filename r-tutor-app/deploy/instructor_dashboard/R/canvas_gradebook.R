# R/canvas_gradebook.R
# Canvas without an LTI integration: the instructor dashboard reads a Canvas
# gradebook export (Grades > Export > Export Entire Gradebook, a CSV), matches
# its students to course sign-ins, and writes a CSV in the same layout for
# Grades > Import. Pure functions, no Shiny and no database, so they can be
# checked in a console.
#
# Matching: the database stores only a keyed hash of the ID each student
# signs in with (student_login_code(), R/db_utils.R). Every ID-like column of
# the export (ID, SIS User ID, SIS Login ID, Integration ID) is hashed with
# the same key and compared, so whichever ID students were told to use, the
# matching column is found without knowing in advance which one it is. The
# names this produces live only in the dashboard session's memory.
#
# Pseudonyms: everywhere names aren't needed (and always on the Tutor tab),
# a student is "Student 3FA2C", taken from a hash of the random student_id.
# It reveals nothing on its own; only the roster match links it to a person.

CANVAS_ID_COLUMNS <- c("ID", "SIS User ID", "SIS Login ID", "Integration ID")
CANVAS_IDENTITY_COLUMNS <- c("Student", "ID", "SIS User ID", "SIS Login ID", "Integration ID", "Section")

#' "Student 3FA2C"-style labels, one per student_id, guaranteed unique.
pseudonym_for <- function(student_id) {
  student_id <- as.character(student_id)
  hashes <- vapply(student_id, function(id) digest::digest(id, algo = "sha256", serialize = FALSE),
                   character(1), USE.NAMES = FALSE)
  n <- 5
  repeat {
    codes <- toupper(substr(hashes, 1, n))
    if (!anyDuplicated(codes[!duplicated(student_id)]) || n >= 16) break
    n <- n + 1
  }
  paste("Student", codes)
}

#' Read a Canvas gradebook export. Drops Canvas's extra rows (Points
#' Possible, the posting-policy row, the Test Student). Every column is read
#' as text so IDs keep their leading zeros.
read_canvas_gradebook <- function(path) {
  raw <- utils::read.csv(path, check.names = FALSE, colClasses = "character",
                         na.strings = character(0), strip.white = TRUE,
                         fileEncoding = "UTF-8-BOM")
  if (!"Student" %in% names(raw)) {
    stop("This doesn't look like a Canvas gradebook export: there's no 'Student' column. In Canvas, use Grades > Export > Export Entire Gradebook.")
  }
  id_cols <- intersect(CANVAS_ID_COLUMNS, names(raw))
  if (length(id_cols) == 0) {
    stop("The file has no ID columns (ID, SIS User ID, SIS Login ID). Export the entire gradebook from Canvas, not a custom view.")
  }
  student <- trimws(raw$Student)
  keep <- nzchar(student) &
    !grepl("points possible", student, ignore.case = TRUE) &
    !tolower(student) %in% c("student, test", "test student")
  roster <- raw[keep, intersect(CANVAS_IDENTITY_COLUMNS, names(raw)), drop = FALSE]
  rownames(roster) <- NULL
  list(roster = roster, id_cols = id_cols)
}

#' Match roster rows to course students. Returns the roster with two added
#' columns: `student_id` (NA if the student never signed in) and
#' `matched_by` (which ID column matched). `students` needs student_id and
#' login_code.
match_roster <- function(gradebook, students, key = Sys.getenv("STUDENT_ID_KEY")) {
  roster <- gradebook$roster
  roster$student_id <- NA_character_
  roster$matched_by <- NA_character_
  known <- students[!is.na(students$login_code), c("student_id", "login_code")]
  for (col in gradebook$id_cols) {
    todo <- is.na(roster$student_id) & nzchar(roster[[col]])
    if (!any(todo)) next
    codes <- student_login_code(roster[[col]][todo], key = key)
    hit <- match(codes, known$login_code)
    rows <- which(todo)[!is.na(hit)]
    roster$student_id[rows] <- as.character(known$student_id[hit[!is.na(hit)]])
    roster$matched_by[rows] <- col
  }
  roster
}

#' Short summary of a roster match, for the dashboard.
roster_match_summary <- function(matched, students) {
  signed_in <- students$student_id[!is.na(students$login_code)]
  list(
    roster_students = nrow(matched),
    matched = sum(!is.na(matched$student_id)),
    never_signed_in = sum(is.na(matched$student_id)),
    sign_ins_not_on_roster = length(setdiff(as.character(signed_in), matched$student_id)),
    matched_by = table(matched$matched_by, useNA = "no")
  )
}

#' Per student and module, the share (0-100) of the module's graded exercises
#' ever passed and of its quizzes ever answered correctly -- the same "done"
#' rule the course's progress gating uses. Exercises and quizzes are kept as
#' separate columns so either can be dropped or reweighted in Canvas.
#' Returns a long data frame: student_id, module_number, kind, score.
module_scores <- function(d, quiz_catalog = NULL, modules = NULL) {
  ex_totals <- d$exercises |> dplyr::count(module_number, name = "total")
  ex_done <- d$attempts |>
    dplyr::filter(passed) |>
    dplyr::distinct(student_id, exercise_id) |>
    dplyr::inner_join(dplyr::select(d$exercises, exercise_id, module_number), by = "exercise_id") |>
    dplyr::count(student_id, module_number, name = "done")

  quiz_keys <- if (!is.null(quiz_catalog)) {
    dplyr::distinct(quiz_catalog, quiz_key, module_number)
  } else {
    dplyr::distinct(d$quiz, quiz_key, module_number)
  }
  quiz_totals <- quiz_keys |> dplyr::count(module_number, name = "total")
  quiz_done <- d$quiz |>
    dplyr::filter(correct, quiz_key %in% quiz_keys$quiz_key) |>
    dplyr::distinct(student_id, quiz_key) |>
    dplyr::inner_join(quiz_keys, by = "quiz_key") |>
    dplyr::count(student_id, module_number, name = "done")

  one_kind <- function(totals, done, kind) {
    grid <- merge(data.frame(student_id = as.character(d$students$student_id)), totals, by = NULL)
    out <- dplyr::left_join(grid,dplyr::mutate(done, student_id = as.character(student_id)),
                            by = c("student_id", "module_number"))
    out$done[is.na(out$done)] <- 0L
    out$kind <- kind
    out$score <- round(100 * out$done / out$total, 1)
    out[, c("student_id", "module_number", "kind", "score")]
  }
  out <- rbind(one_kind(ex_totals, ex_done, "Exercises"), one_kind(quiz_totals, quiz_done, "Quizzes"))
  if (!is.null(modules)) out <- out[out$module_number %in% modules, ]
  out[order(out$module_number, out$kind, out$student_id), ]
}

#' The Canvas column name for one module's score. Canvas creates a new
#' assignment for any column name it doesn't recognize, so keep these stable:
#' renaming one later creates a second assignment.
canvas_column_name <- function(module_number, kind) sprintf("R Tutor Module %d %s", module_number, kind)

#' The rows to upload to Canvas (Grades > Import): the export's identity
#' columns, a Points Possible row, then one column per module and kind.
#' `zero_if_never_signed_in`: TRUE gives 0 to roster students with no course
#' sign-in; FALSE leaves them blank (Canvas then leaves their grade alone).
canvas_import_table <- function(matched, scores, zero_if_never_signed_in = TRUE) {
  ident <- matched[, intersect(CANVAS_IDENTITY_COLUMNS, names(matched)), drop = FALSE]
  scores$column <- canvas_column_name(scores$module_number, scores$kind)
  cols <- unique(scores$column[order(scores$module_number, scores$kind)])
  out <- ident
  for (col in cols) {
    s <- scores[scores$column == col, ]
    vals <- s$score[match(matched$student_id, s$student_id)]
    vals <- ifelse(is.na(matched$student_id), if (zero_if_never_signed_in) 0 else NA, vals)
    out[[col]] <- ifelse(is.na(vals), "", format(vals, trim = TRUE, drop0trailing = TRUE))
  }
  points <- as.data.frame(as.list(stats::setNames(rep("", ncol(out)), names(out))), check.names = FALSE)
  points$Student <- "    Points Possible"
  points[cols] <- "100"
  rbind(points, out)
}

#' Iframe code for embedding one module on a Canvas page.
canvas_embed_code <- function(course_url, module_number, first_topic_id, height = 900) {
  src <- sprintf("%s?module=%d#section-%s", sub("/*$", "/", course_url), module_number, first_topic_id)
  sprintf('<iframe src="%s" title="R Tutor: Module %d" width="100%%" height="%d" style="border: 0;" allow="clipboard-write"></iframe>',
          src, module_number, height)
}
