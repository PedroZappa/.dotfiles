; extends

; Doc annotations get their own captures so tags can be colored independently
; of ordinary LuaDoc keywords. Upstream @keyword captures still apply.

[
  "@module"
  "@class"
  "@type"
  "@alias"
  "@field"
  "@generic"
  "@vararg"
  "@diagnostic"
  "@cast"
  "@deprecated"
  "@meta"
  "@source"
  "@version"
  "@operator"
  "@nodiscard"
  "@overload"
  "@enum"
  "@language"
  "@see"
  "@as"
  "extends"
  (diagnostic_identifier)
] @comment.tag

"@return" @comment.tag.return
"@param" @comment.tag.parameter

[
  "@private"
  "@protected"
  "@public"
  "@package"
  "private"
  "protected"
  "public"
  "package"
] @comment.tag.modifier
