; extends

; Doxygen tags get their own captures on top of the upstream @keyword captures.

((tag_name) @comment.tag
  (#set! priority 110))

((tag_name) @comment.tag.return
  (#any-of? @comment.tag.return "@return" "\\return")
  (#set! priority 115))

((tag_name) @comment.tag.parameter
  (#any-of? @comment.tag.parameter "@param" "\\param")
  (#set! priority 115))

((tag_name) @comment.tag.modifier
  (#any-of? @comment.tag.modifier
    "@private" "\\private"
    "@protected" "\\protected"
    "@public" "\\public"
    "@package" "\\package")
  (#set! priority 115))
