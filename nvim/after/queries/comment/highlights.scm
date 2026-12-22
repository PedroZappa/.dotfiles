; extends

; The updated tree-sitter-comment grammar removed the `text` node, so doc
; annotation tags cannot be captured from the generic comment language.
; @param/@return/modifier highlighting is handled by the language-specific
; luadoc, jsdoc and doxygen queries in after/queries/.
