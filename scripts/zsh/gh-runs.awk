# Colour and align the tab-separated `gh run list` table from ghw.
# The first jq row is the header; every other row is one workflow run.
# Widths come from the visible rows. When the terminal is too narrow, the
# rightmost columns are dropped instead of wrapping lines.
function paint(text, code) {
  return "\033[" code "m" text "\033[0m"
}

function field(text, width, truncate) {
  if (truncate && length(text) > width) {
    if (width <= 1) text = substr(text, 1, 1)
    else text = substr(text, 1, width - 1) "…"
  }
  return sprintf("%-" width "s", text)
}

function total_width(count,   i, sum) {
  sum = count - 1
  for (i = 1; i <= count; i++) sum += width[i]
  return sum
}

BEGIN {
  FS = "\t"
  if (cols !~ /^[0-9]+$/) cols = 100
  split("2 18 8 13 12 9 6 5 11", minw, " ")
  spaces = "                                                                "
}

NR == 1 {
  for (i = 1; i <= 9; i++) header[i] = $i
  next
}

{
  n++
  for (i = 1; i <= 9; i++) {
    rows[n, i] = $i
    if (length($i) > width[i]) width[i] = length($i)
  }
}

END {
  # Compact live header: branch and interval left, clock right.
  maxleft = cols - length(now) - 1
  if (maxleft < 1) left = ""
  else if (length(title) > maxleft) left = substr(title, 1, maxleft)
  else left = title
  gap = cols - length(left) - length(now) - 1
  if (gap < 1) gap = 1
  printf "%s%s%s\n",
    paint(left, "1;36"), substr(spaces, 1, gap), paint(now, "2")

  for (i = 1; i <= 9; i++) {
    if (length(header[i]) > width[i]) width[i] = length(header[i])
    if (minw[i] > width[i]) width[i] = minw[i]
  }

  # Keep the most columns possible. A trailing column may shrink to its
  # minimum, but no column is rendered at a one-character stub width.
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

  # If even those cannot fit, cap the widest fields to the available space.
  available = cols - (shown - 1)
  for (pass = 1; pass <= 2; pass++) {
    for (i = shown; i >= 1; i--) {
      others = 0
      for (j = 1; j <= shown; j++) if (j != i) others += width[j]
      cap = available - others
      if (cap < 1) cap = 1
      if (width[i] > cap) width[i] = cap
    }
  }

  line = ""
  for (i = 1; i <= shown; i++) {
    if (i > 1) line = line " "
    line = line paint(field(header[i], width[i], 1), "1;4")
  }
  print line

  for (r = 1; r <= n; r++) {
    code = (rows[r, 1] == "✓") ? "32" : ((rows[r, 1] == "✗") ? "31" : "33")
    line = ""
    for (i = 1; i <= shown; i++) {
      if (i > 1) line = line " "
      if (i == 1) part = paint(field(rows[r, i], width[i], 0), code)
      else if (i == 2) part = paint(field(rows[r, i], width[i], 1), code)
      else if (i == 5) part = field(rows[r, i], width[i], 1)
      else {
        colour = (i == 3) ? "32" : ((i == 4) ? "34" : ((i == 6) ? "36" : ((i == 7) ? "35" : ((i == 8) ? "34" : "2"))))
        part = paint(field(rows[r, i], width[i], 1), colour)
      }
      line = line part
    }
    print line
  }
}
