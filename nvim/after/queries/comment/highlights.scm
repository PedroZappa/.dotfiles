; extends

; Doc annotation tags are parsed as plain `text` nodes by the comment grammar.
; Capturing them here works even in files with many comments, where language
; injections such as luadoc are not always built.

("text" @comment.tag.parameter
  (#any-of? @comment.tag.parameter "@param" "@arg" "@argument")
  (#set! priority 210))

("text" @comment.tag.return
  (#any-of? @comment.tag.return "@return" "@returns")
  (#set! priority 210))

("text" @comment.tag.modifier
  (#any-of? @comment.tag.modifier "@private" "@protected" "@public" "@package")
  (#set! priority 210))

("text" @comment.tag
  (#lua-match? @comment.tag "^@[a-zA-Z]")
  (#set! priority 205))
