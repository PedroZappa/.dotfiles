; extends

; JSDoc tags get their own captures on top of the upstream @keyword captures.

((tag_name) @comment.tag
  (#set! priority 110))

((tag_name) @comment.tag.return
  (#eq? @comment.tag.return "@return")
  (#set! priority 115))

((tag_name) @comment.tag.parameter
  (#any-of? @comment.tag.parameter "@param" "@arg" "@argument")
  (#set! priority 115))

((tag_name) @comment.tag.modifier
  (#any-of? @comment.tag.modifier "@private" "@protected" "@public" "@package")
  (#set! priority 115))
