discard """
  matrix: "--mm:refc; --mm:orc"
  targets: "c js"
"""

# The content of `script` and `style` is text up to the matching end tag,
# see "script data state" and "RAWTEXT state" in the HTML specification.
# https://github.com/nim-lang/Nim/issues/12202

import ../../src/htmlparser
import std/[assertions, strutils, strtabs, xmltree]
from std/streams import newStringStream

proc parsed(html: string; expectedErrors = 0): XmlNode =
  var errors: seq[string] = @[]
  result = parseHtml(newStringStream(html), "input", errors)
  doAssert errors.len == expectedErrors, $errors

proc script(content: string): string =
  ## the text of the script of a document that goes on after the script
  let tree = parsed("<div><script>" & content & "</script><p>after</p></div>")
  doAssert tree.len == 2, $tree
  doAssert tree[1].tag == "p" and tree[1].innerText == "after", $tree
  let node = tree[0]
  doAssert node.tag == "script"
  if node.len > 0:
    doAssert node.len == 1 and node[0].kind == xnText, $tree
  result = node.innerText

block: # the example of the issue
  let tree = parseHtml("""
<!DOCTYPE html>
<html lang="en">
    <head>
        <title>Title</title>
        <script>if(window<window){}</script>
    </head>
    <body><p>x</p></body>
</html>
""")
  doAssert tree.findAll("script")[0].innerText == "if(window<window){}"
  doAssert tree.findAll("window").len == 0
  doAssert tree.findAll("body").len == 1
  doAssert tree.findAll("p")[0].innerText == "x"

block: # markup, entities and lookalikes of the end tag are text
  for s in ["", " ", "a && b", "a &amp; b", "<b>x</b>", "'<scr' + 'ipt>'",
            "</", "</b>", "</scriptx>", "</ script>", "a</scrip", "<!DOCTYPE x>",
            "<![CDATA[x]]>", "<?x?>", "a / b // c", "\n  x\n", "<", "\xc3\xa9"]:
    doAssert script(s) == s, s
  doAssert script("a\c\Lb\cc") == "a\Lb\Lc"

block: # the end tag may be in any case and may have white space
  for e in ["</SCRIPT>", "</script >", "</script\n>", "</Script\t>", "</script/>",
            "</script a=b>"]:
    let tree = parsed("<div><script>x<y" & e & "<p>after</p></div>")
    doAssert tree.len == 2, $tree
    doAssert tree[0].innerText == "x<y"
    doAssert tree[1].innerText == "after"

block: # the end tag ends the script inside a string literal, too
  let tree = parsed("<div><script>var s=\"</script>\";</div>")
  doAssert tree[0].innerText == "var s=\""
  doAssert tree[1].text == "\";"

block: # a script inside of an HTML comment inside of a script
  for s in ["<!-- <script>x</script> -->", "<!-- <script>x</script> y",
            "<!-- <script> --> x", "<!-- <scripty> -->", "<!-- x -->",
            "<!--><script>", "<!---><script>", "<script>"]:
    doAssert script(s) == s, s

block: # attributes are kept
  let tree = parsed("<div><script type=\"a\" async>1<2</script><p>after</p></div>")
  doAssert tree[0].attr("type") == "a"
  doAssert tree[0].attrs.len == 2
  doAssert tree[0].innerText == "1<2"
  doAssert tree[1].innerText == "after"

block: # a self-closing element is empty: this is how an empty one is printed
  for s in ["<script/>", "<script />", "<script src=\"a\"/>", "<script src=\"a\" />"]:
    let tree = parsed("<div>" & s & "<p>after</p></div>")
    doAssert tree.len == 2, $tree
    doAssert tree[0].tag == "script" and tree[0].len == 0
    doAssert tree[1].innerText == "after"
  let tree = parsed("<div><script src=\"a\"></script><p>after</p></div>")
  doAssert $parsed($tree) == $tree
  # but the slash may be the end of an unquoted value
  doAssert parsed("<div><script src=a/>1<2</script></div>")[0].innerText == "1<2"

block: # style is raw text, but the comment rule is only for scripts
  let tree = parsed("<div><style>a > b { content: \"<i>&amp;\" }</style><p>after</p></div>")
  doAssert tree[0].innerText == "a > b { content: \"<i>&amp;\" }"
  doAssert tree[1].innerText == "after"
  doAssert parsed("<div><style><!-- <style> </style><p>after</p></div>").len == 2

block: # without an end tag, the rest is text
  let tree = parsed("<div><script>x<p>y</p>", 2)
  doAssert tree[0].innerText == "x<p>y</p>"

block: # the lexer refills its buffer of 8192 bytes at '/', CR and LF
  for sep in ["/", "\n"]:
    for shift in 8150 .. 8210:
      let s = sep & 'x'.repeat(shift) & "<a></b><!-- <script></script> -->\n1<2"
      doAssert script(s) == s, $shift
      # the start and the end tag at the boundary
      let pad = "<!--" & sep & 'x'.repeat(shift) & "-->"
      for start in ["<script>", "<script\n>", "<script a=b>"]:
        let tree = parsed("<div>" & pad & start & "1<2</script\n><p>after</p></div>")
        doAssert tree.len == 3, $shift
        doAssert tree[1].innerText == "1<2"
        doAssert tree[2].innerText == "after"
      let tree = parsed("<div>" & pad & "<script/><p>after</p></div>")
      doAssert tree.len == 3 and tree[1].len == 0 and tree[2].innerText == "after"

block: # at the maximum depth
  let tree = parseHtml("<div>".repeat(htmlMaxDepth + 2) & "<script>1<2</script>")
  doAssert tree.findAll("script")[0].innerText == "1<2"
