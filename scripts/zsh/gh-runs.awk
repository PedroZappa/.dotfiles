# Format the TSV stream from gh-runs.sh into a coloured, width-aware table.
# H rows define headers, R rows are runs, J rows are jobs of the current run.
# Rightmost run columns are dropped when the terminal is too narrow; job lines
# are truncated rather than wrapped. Output is capped at `maxrows` lines from
# the top, so the title and header always stay visible in a short pane.
function paint(text, code) {
  return "\033[" code "m" text "\033[0m"
}

# Print a newline *before* each line after the first, so a frame that fills
# the screen never emits a trailing newline that would scroll the top off.
function emit(line) {
  if (maxrows > 0 && printed >= maxrows) return
  if (printed > 0) printf "\n"
  printf "%s", line
  printed++
}

$1 == "W" {
  warn[++wc] = substr($0, 3)
  next
}

function field(text, width, truncate) {
  if (truncate && length(text) > width) {
    if (width <= 1) text = substr(text, 1, 1)
    else text = substr(text, 1, width - 1) "…"
  }
  return sprintf("%-" width "s", text)
}

# Status icons are single-column glyphs but multi-byte in UTF-8. Byte-oriented
# awk counts their bytes, so %-Ns padding would misalign every later column.
# Pad by visual cells instead: one cell for the icon, the rest as spaces.
function icon_field(icon, width) {
  return icon substr(spaces, 1, width - 1)
}

BEGIN {
  FS = "\t"
  if (cols !~ /^[0-9]+$/) cols = 100
  if (maxrows !~ /^[0-9]+$/) maxrows = 0
  split("2 12 18 8 13 9 6 5 11", minw, " ")
  spaces = "                                                                "
}

$1 == "H" {
  for (i = 1; i <= 9; i++) header[i] = $(i + 1)
  next
}

$1 == "R" {
  n++
  for (i = 1; i <= 9; i++) {
    rows[n, i] = $(i + 1)
    if (i > 1 && length($(i + 1)) > width[i]) width[i] = length($(i + 1))
  }
  next
}

$1 == "J" {
  jc[n]++
  jobs[n, jc[n], 1] = $2
  jobs[n, jc[n], 2] = $3
  jobs[n, jc[n], 3] = $4
  jobs[n, jc[n], 4] = $5
  if (length($3) > width[4]) width[4] = length($3)
  next
}

END {
  maxleft = cols - length(now) - 1
  if (maxleft < 1) left = ""
  else if (length(title) > maxleft) left = substr(title, 1, maxleft)
  else left = title
  gap = cols - length(left) - length(now) - 1
  if (gap < 1) gap = 1
  emit(sprintf("%s%s%s", paint(left, "1;36"), substr(spaces, 1, gap), paint(now, "2")))

  for (w = 1; w <= wc; w++) emit(paint(warn[w], "1;33"))

  for (i = 1; i <= 9; i++) {
    if (length(header[i]) > width[i]) width[i] = length(header[i])
    if (minw[i] > width[i]) width[i] = minw[i]
  }

  shown = 1
  for (k = 9; k >= 4; k--) {
    needed = k - 1
    for (i = 1; i < k; i++) needed += width[i]
    needed += (minw[k] < width[k]) ? minw[k] : width[k]
    if (needed <= cols) {
      shown = k
      break
    }
  }
  if (shown == 1) {
    shown = 9
    while (shown > 1) {
      needed = shown - 1
      for (i = 1; i <= shown; i++) needed += minw[i]
      if (needed <= cols) break
      shown--
    }
  }

  available = cols - (shown - 1)
  minimums = 0
  for (i = 1; i <= shown; i++) minimums += minw[i]
  for (pass = 1; pass <= 2; pass++) {
    for (i = shown; i >= 1; i--) {
      others = 0
      for (j = 1; j <= shown; j++) if (j != i) others += width[j]
      cap = available - others
      if (minimums <= available && cap < minw[i]) cap = minw[i]
      if (cap < 1) cap = 1
      if (width[i] > cap) width[i] = cap
    }
  }

  line = ""
  for (i = 1; i <= shown; i++) {
    if (i > 1) line = line " "
    line = line paint(field(header[i], width[i], 1), "1;4")
  }
  emit(line)

  for (r = 1; r <= n; r++) {
    code = (rows[r, 1] == "✓") ? "32" : ((rows[r, 1] == "✗") ? "31" : "33")
    line = ""
    for (i = 1; i <= shown; i++) {
      if (i > 1) line = line " "
      if (i == 1) part = paint(icon_field(rows[r, i], width[i]), code)
      else if (i == 3) part = paint(field(rows[r, i], width[i], 1), code)
      else if (i == 2) part = field(rows[r, i], width[i], 1)
      else {
        colour = (i == 4) ? "32" : ((i == 5) ? "34" : ((i == 6) ? "36" : ((i == 7) ? "35" : ((i == 8) ? "34" : "2"))))
        part = paint(field(rows[r, i], width[i], 1), colour)
      }
      line = line part
    }
    emit(line)

    for (k = 1; k <= jc[r]; k++) {
      icon = jobs[r, k, 1]
      runtime = jobs[r, k, 2]
      label = jobs[r, k, 3]
      detail = jobs[r, k, 4]
      code = (icon == "✓") ? "32" : ((icon == "✗") ? "31" : ((icon == "●") ? "36" : ((icon == "○") ? "33" : "2")))
      if (shown >= 4) {
        lw = width[2]
        room = cols - width[1] - width[3] - width[4] - 6
      } else if (shown >= 2) {
        lw = width[2]
        room = cols - width[1] - 25
      } else {
        lw = 20
        room = cols - 26
      }
      if (room < 1) room = 1
      if (lw > room) lw = room
      if (shown >= 4) {
        line = "   " paint(icon_field(icon, width[1]), code) " " field(label, lw, 1) " " paint(field(detail, width[3], 1), "2") " " paint(field(runtime, width[4], 1), "2")
      } else if (shown >= 2) {
        line = "   " paint(icon_field(icon, width[1]), code) " " field(label, lw, 1) " " paint(field(runtime, 8, 1), "2") " " paint(field(detail, 11, 1), "2")
      } else {
        line = "   " paint(icon_field(icon, 1), code) " " field(label, lw, 1) " " paint(field(runtime, 8, 1), "2") " " paint(field(detail, 11, 1), "2")
      }
      emit(line)
    }
  }

  if (printed > 0 && (maxrows == 0 || printed < maxrows)) printf "\n"
}
